"""Cross-check the shared C compiler against a separate Python reader."""
from pathlib import Path
import ctypes as ct, struct, zlib, json, collections, os, tempfile, subprocess
root=Path(__file__).resolve().parents[1]
os.chdir(root)
crc=zlib.crc32
tmp=tempfile.TemporaryDirectory()
lib=Path(tmp.name)/'codec.so'
subprocess.run([os.getenv('CC','cc'),'-std=c99','-Wall','-Wextra','-Werror','-O2','-fPIC','-shared','Firmware/ui_pack.c','Firmware/compiler.c','-o',str(lib)],check=True)
c=ct.CDLL(str(lib))
c.uif_compile.argtypes=[ct.c_char_p,ct.c_uint32,ct.c_void_p,ct.c_uint32]
c.uif_compile.restype=ct.c_uint32
c.uif_validate.argtypes=[ct.c_char_p,ct.c_uint32]
def u(b,i):return struct.unpack_from('<I',b,i)[0]
def put(b,i,v):struct.pack_into('<I',b,i,v)
def encode(b):
    out=ct.create_string_buffer(len(b))
    n=c.uif_compile(b,len(b),out,len(b))
    assert 0<n<=len(b) and not c.uif_validate(out,n)
    return out.raw[:n]
def decode(data,i):
    p=32+i*32
    w,h,s=struct.unpack_from('<HHH',data,p+6)
    mode=data[p+28]
    offset,length=u(data,p+16),u(data,p+20)
    b=data[offset:offset+length]
    assert crc(b)==u(data,p+24)
    if not mode:return b
    out=bytearray()
    for y in range(h):
        if mode==1:
            for count,color in struct.iter_unpack('>B2s',b[u(b,4*y):u(b,4*y+4)]):
                out+=color*count
        else:
            bits={2:4,3:8,4:2,5:4}[mode]
            start={2:32,3:512,4:0,5:0}[mode]+y*((bits*w+7)//8)
            for x in range(w):
                k=(b[start+x*bits//8]>>(8-bits-x*bits%8))&((1<<bits)-1)
                if mode in (2,3):out+=b[k*2:k*2+2]
                else:out.append(k*255//((1<<bits)-1))
        assert len(out)==s*(y+1)
    return bytes(out)
def compare(b):
    d=encode(b)
    assert d[:4]==b'UIF2' and u(d,24)==crc(d[32:]) and u(d,20)==len(d)
    stats=collections.Counter()
    for i in range(u(b,8)):
        p=32+i*32
        assert b[p:p+16]==d[p:p+16]
        start=u(b,p+16)
        assert decode(d,i)==b[start:start+u(b,p+20)]
        stats[d[p+28]]+=1
        if u(d,p+28)>>8:stats['shared']+=1
    print(len(b),'->',len(d),dict(stats))
    return d
def sample(w,h,fmt,raw):
    body=struct.pack('<IBB5H4I',42,6,fmt,w,h,len(raw)//h,0,0,64,len(raw),crc(raw),0)+raw+bytes(-len(raw)%4)
    return struct.pack('<4sHH6I',b'UIF1',1,32,1,32,64,32+len(body),crc(body),0)+body
def bad(d):
    x=bytes(d)
    assert c.uif_validate(x,len(x))!=0
def repair(d):
    put(d,56,crc(d[64:64+u(d,52)]))
    put(d,24,crc(d[32:]))
for fmt,mode,step in [(2,4,85),(2,5,17),(2,0,1),(3,2,11),(3,3,61),(3,0,317),(3,1,1)]:
    w,h=261,5
    pixels=bytes((i%(255//step+1))*step for i in range(w*h)) if fmt==2 else b''.join(struct.pack('>H',i%step) for i in range(w*h))
    d=compare(sample(w,h,fmt,pixels))
    assert d[60]==mode
    bad(d[:-1])
    bad(d[:80]+bytes([d[80]^1])+d[81:])
    if mode==1:
        a=bytearray(d);a[64+4*(h+1)]=0;repair(a);bad(a)
        a=bytearray(d);put(a,68,0xffffffff);repair(a);bad(a)
for name in ['Door.reference.bin','Unlock.reference.bin']:
    compare((Path('Examples')/name).read_bytes())
base=Path('Examples/default')
src=(base/'ui_assets.bin').read_bytes()
packed=compare(src)
assert packed==encode(src)
a=bytearray(packed)
put(a,60,256);put(a,24,crc(a[32:]));bad(a)
dest=Path('Examples/UIF2')
if os.getenv('WRITE_FIXTURE')=='1':
    dest.mkdir(exist_ok=True)
    m=json.loads((base/'ui_assets.json').read_text())
    m.update(version=2,totalBytes=len(packed),originalBytes=len(src))
    for i,e in enumerate(m['entries']):
        off=32+32*i
        e.update(offset=u(packed,off+16),length=u(packed,off+20),crc32=u(packed,off+24),codec=packed[off+28])
        r=u(packed,off+28)>>8
        if r:e.update(sharedWith=m['entries'][r-1]['id'])
    (dest/'ui_assets.json').write_text(json.dumps(m,indent=2,ensure_ascii=False))
    (dest/'ui_assets.h').write_text((base/'ui_assets.h').read_text().replace('UI_PACK_BYTES '+str(len(src)), 'UI_PACK_BYTES '+str(len(packed))))
    (dest/'ui_assets.bin').write_bytes(packed)
    (dest/'NOTO-LICENSE.txt').write_bytes((base/'NOTO-LICENSE.txt').read_bytes())
assert (dest/'ui_assets.bin').read_bytes()==packed
print('Independent pixel comparison, deterministic output and invalid data checks passed')
