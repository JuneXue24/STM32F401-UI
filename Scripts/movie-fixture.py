"""Use the shared C region finder and compressor on the known default XYD frames."""
from pathlib import Path
import os, tempfile, ctypes as ct, subprocess, struct, json, zlib, shutil
os.chdir(Path(__file__).resolve().parents[1])
tmp=tempfile.TemporaryDirectory()
lib=Path(tmp.name)/'movie.so'
subprocess.run([os.getenv('CC','cc'),'-std=c99','-O2','-fPIC','-shared','Firmware/compiler.c','Firmware/ui_pack.c','-o',str(lib)],check=True)
c=ct.CDLL(str(lib))
c.uif_dirty.argtypes=[ct.c_char_p,ct.c_char_p]
c.uif_dirty.restype=ct.c_uint32
c.uif_compile.argtypes=[ct.c_char_p,ct.c_uint32,ct.c_void_p,ct.c_uint32]
source=Path('Examples/default')
m=json.loads((source/'ui_assets.json').read_text())
data=(source/'ui_assets.bin').read_bytes()
frames=[e for e in m['entries'] if e['kind']==5]
def compile_movie(delta):
    offset=32+len(frames)*32
    records=bytearray()
    body=bytearray()
    prev=None
    entries=[]
    pixels=0
    for i,e in enumerate(frames):
        frame=data[e['offset']:e['offset']+e['length']]
        rect=c.uif_dirty(prev if delta else None,frame)
        x,y,w,h=struct.pack('<I',rect)
        w+=1;h+=1
        if rect==65535:
            assert frame==prev
            raw=bytes(2)
        else:
            raw=b''.join(frame[480*j+2*x:480*j+2*(x+w)] for j in range(y,y+h))
            pixels+=w*h
        prev=frame
        id=0x05000000+i
        records+=struct.pack('<IBB5H4I',id,5,3,w,h,2*w,rect&65535,e['duration'],offset+len(body),len(raw),zlib.crc32(raw),0)
        body+=raw+bytes(-len(raw)%4)
        entries.append(dict(id=id,name='frame_%03d'%i,category='动画时间轴',kind=5,format=3,width=w,height=h,stride=2*w,advance=rect&65535,duration=e['duration']))
    payload=records+body
    pack=struct.pack('<4sHH6I',b'UIF1',1,32,len(frames),32,offset,32+len(payload),zlib.crc32(payload),0)+payload
    dst=ct.create_string_buffer(len(pack))
    size=c.uif_compile(pack,len(pack),dst,len(pack))
    assert size>0
    b=dst.raw[:size]
    print('delta',delta,'frames',len(entries),'ms',sum(e['duration'] for e in entries),'LCD bytes',pixels*2,'pack bytes',size)
    for i,e in enumerate(entries):
        start,n,crc,codec=struct.unpack_from('<4I',b,48+32*i)
        e.update(offset=start,length=n,crc32=crc,codec=codec&255)
        if codec>>8:e.update(sharedWith=entries[(codec>>8)-1]['id'])
    return b,dict(version=2,totalBytes=size,capacity=m['capacity'],baseAddress=m['baseAddress'],entries=entries,originalBytes=len(pack))
full,_=compile_movie(False)
b,output=compile_movie(True)
dest=Path('Examples/XYD')
if os.getenv('WRITE_FIXTURE')=='1':
    dest.mkdir(exist_ok=True)
    (dest/'ui_assets.bin').write_bytes(b)
    (dest/'ui_assets.json').write_text(json.dumps(output,ensure_ascii=False,indent=2))
    header=['#ifndef UI_ASSETS_H','#define UI_ASSETS_H','#include <stdint.h>',f'#define UI_PACK_BYTES {len(b)}u','#define UI_PACK_SUGGESTED_BASE 0x200000u']
    for e in output['entries']:
        header.append('#define UI_%s_%X 0x%xu'%(e['name'].upper(),e['id'],e['id']))
    (dest/'ui_assets.h').write_text('\n'.join(header+['#endif','']))
    shutil.copy(source/'NOTO-LICENSE.txt',dest)
assert b==(dest/'ui_assets.bin').read_bytes()
# Single-pixel changes at opposite corners and long holds.
black=bytes(115200)
assert c.uif_dirty(black,black)==65535
assert c.uif_dirty(black,b'\x01'+black[1:])==0
assert c.uif_dirty(black,black[:-1]+b'\x01')==0xefef
assert c.uif_dirty(black,b'\x01'+black[1:-1]+b'\x01')==0xefef0000
