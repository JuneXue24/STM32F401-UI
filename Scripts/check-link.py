"""Run the actual POSIX host and portable receiver across a pseudo-terminal."""
from pathlib import Path
import os,pty,subprocess,tempfile,threading,ctypes as c,select,struct,zlib
os.chdir(Path(__file__).resolve().parents[1])
assert Path('Firmware/link_wire.h').read_bytes()==Path('Sources/UIResourceCore/RuntimeFiles/link_wire.h').read_bytes()
tmp=tempfile.TemporaryDirectory()
lib=Path(tmp.name)/'link.so'
subprocess.run([os.getenv('CC','cc'),'-std=gnu11','-fPIC','-shared','-O2','-Wall','-Wextra','-Werror','-DDL_TIMEOUT=180','-ISources/UIResourceCore/RuntimeFiles','Firmware/link_host.c','Firmware/ui_pack.c','Firmware/compiler.c','Sources/UIResourceCore/RuntimeFiles/link_receiver.c','Scripts/link-sim.c','-o',str(lib)],check=True)
d=c.CDLL(str(lib))
u=c.c_uint32
cb=c.CFUNCTYPE(c.c_int,c.c_void_p,u,u,u,u)
d.dl_serial.argtypes=[c.c_char_p,c.c_int,c.c_int,c.c_char_p,u,c.POINTER(u),c.POINTER(u),cb,c.c_void_p]
d.received.argtypes=[c.c_ubyte,c.c_void_p]
base=0x200000;span=65536
def restart():assert d.reset(base,span)==0
for a,n in [(0,span),(base+1,span),(base,0),(base,span+1),(0x7ff000,8192)]:
    assert d.reset(a,n)!=0
restart()
def packet(op,seq,off=0,arg=0,data=b''):
    b=struct.pack('<4sBBHIIII',b'UDL1',op,0,len(data),33,seq,off,arg)+data
    return b+struct.pack('<I',zlib.crc32(b))
def feed(b):
    buf=c.create_string_buffer(284)
    replies=[]
    for v in b:
        n=d.received(v,buf)
        if n:replies.append(buf.raw[:n])
    return replies
d.permit(1)
for invalid in [packet(4,2,1),packet(4,2,span),packet(5,2,0,0,b'X'),packet(3,2,4095,256)]:
    restart()
    assert feed(b'bad123'+packet(1,0))[0][5]==0
    assert feed(packet(2,1,base,4096,b'\1'))[0][5]==0
    assert feed(invalid)[0][5]==2
assert not d.stats(0) and not d.stats(1)
restart()
master,slave=pty.openpty()
name=os.ttyname(slave).encode()
stop=threading.Event()
drop=set()
cut=threading.Event()
def board():
    while not stop.is_set():
        if not select.select([master],[],[],0.02)[0]:continue
        for reply in feed(os.read(master,4096)):
            op=reply[4]&127
            if op==5 and cut.is_set():
                cut.clear()
                restart()
                continue
            if op in drop:
                drop.remove(op)
                if op==3:os.write(master,reply[:-1]+bytes([reply[-1]^1]))
                continue
            os.write(master,reply[:5])
            os.write(master,reply[5:])
worker=threading.Thread(target=board,daemon=True)
worker.start()
src=Path('Examples/RuntimeKit/ui_assets.bin').read_bytes()
history=[]
def transfer(mode,expected,data=src,addr=base,stop_after=None):
    history.clear()
    @cb
    def note(_,done,total,skip,retries):
        history.append((done,total,skip,retries))
        return int(stop_after is not None and done>=stop_after)
    a,n=u(addr),u(span)
    rc=d.dl_serial(name,115200,mode,data,len(data),c.byref(a),c.byref(n),note,None)
    assert rc==expected,(mode,rc,expected,history[-1:])
    if mode==0:assert a.value==base and n.value==span
try:
    transfer(0,0,b'',0)
    transfer(1,-6)
    transfer(2,-8,src[:-1])
    transfer(2,-5,addr=base+4096)
    transfer(2,-5,Path('Examples/UIF2/ui_assets.bin').read_bytes())
    d.permit(0)
    transfer(2,-101)
    assert not d.stats(0) and not d.stats(1)
    print('PASS partition bounds, malformed BIN, read-only mismatch, disarmed device')
    d.permit(1)
    drop.update([3,4,5])
    transfer(2,-7,stop_after=8192)
    assert not drop and history[-1][3]==3
    assert d.stats(0)==2 and d.stats(1)==32
    print('PASS corrupted reply, lost erase/page ACKs; exactly 2 erases / 32 pages')
    restart()
    transfer(2,0)
    assert history[-1][2]==8192 and d.stats(0)==13 and d.stats(1)==202
    transfer(1,0)
    transfer(2,0)
    assert history[-1][2]==len(src) and d.stats(0)==13 and d.stats(1)==202
    print('PASS 51504 B, interrupted after 8192 B; reset, resume, reupload without additional writes')
    alt=Path('Examples/XYD/ui_assets.bin').read_bytes()
    d.flip()
    transfer(2,-6,alt)
    transfer(2,0,alt)
    transfer(1,0,alt)
    cut.set()
    transfer(2,-4)
    assert not cut.is_set()
    transfer(2,0)
    transfer(1,0)
    print("PASS loss of receiver state after first page, timeout and sector repair")
    assert not d.stats(2)
    print('PASS injected flash mismatch detected and repaired, zero out-of-range accesses')
finally:
    stop.set();worker.join(1)
    os.close(master);os.close(slave)
