"""Build the reference kit from previously verified page and font fixtures."""
from pathlib import Path
import json,os,plistlib,struct,zlib,subprocess,tempfile,ctypes as C,shutil,re
os.chdir(Path(__file__).resolve().parents[1])
work=tempfile.TemporaryDirectory()
lib=Path(work.name)/'kit.so'
subprocess.run([os.getenv('CC','cc'),'-std=c99','-O2','-fPIC','-shared','Firmware/compiler.c','Firmware/ui_pack.c','Firmware/pages.c','-o',str(lib)],check=True)
c=C.CDLL(str(lib))
c.uif_compile.argtypes=[C.c_char_p,C.c_uint32,C.c_void_p,C.c_uint32]
c.uif_pages.argtypes=[C.c_void_p,C.c_uint32,C.c_void_p,C.c_uint32,C.c_int]
archive=plistlib.load(open('Examples/Door.uifstudio','rb'))
archive['version']=5
values=[]
sheetData=Path('Examples/Door.reference.bin').read_bytes()
base=Path('Examples/default')
assets=(base/'ui_assets.bin').read_bytes()
entries=[]
for e in json.load(open(base/'ui_assets.json'))['entries']:
    if e['kind']==1:
        entries.append((e,assets[e['offset']:e['offset']+e['length']]))
        if e['id']==65: a=entries[-1][1]
for i,s in enumerate(archive['sheets']):
    fields=[(78,10,60,14),(178,10,48,14),(48,170,144,14),(12,202,216,32)]
    s['content']['live']=[]
    values.append(s['id'])
    for k,(x,y,w,h) in enumerate(fields):
        enabled=i==1 or k==0
        s['content']['live'].append(dict(enabled=enabled,x=x,y=y,width=w,height=h,color=1))
        values.extend([x,y,w,h,65535] if enabled else [0]*5)
    raw=sheetData[96+i*115200:96+(i+1)*115200]
    entries.append((dict(id=s['id'],name=s['title'],category='自定义页面',kind=4,format=3,width=240,height=240,stride=480,advance=0,duration=0),raw))
# Two A8 sample glyphs derived from the built-in 10x14 ASCII bitmap.
slots=[]
for slot,scale in enumerate([1,2]):
    w,h=10*scale,14*scale
    def bit(x,y):
        return 0<=x<w and 0<=y<h and a[(y//scale)*2+(x//scale)//8] & (128>>((x//scale)%8))
    mask=bytes(255 if bit(x,y) else (85 if bit(x-1,y) else 0) for y in range(h) for x in range(w))
    rgba=b''.join(bytes([255,255,255,m]) for m in mask)
    name='U_0041_%dpx_PixelDemo'%h
    uid=0x40000041+(slot<<21)
    face=dict(name='PixelDemo',size=h)
    archive['faces'].append(face)
    slots.append(dict(**face,slot=slot,glyphCount=1))
    record=dict(id=uid,name=name,category='Unicode 字库',kind=1,width=w,height=h,advance=w+2)
    archive['records'].append(dict(**record,rgba=rgba,crc=zlib.crc32(rgba)))
    entries.append((dict(**record,format=2,stride=w,duration=0),mask))
out=Path('Examples/RuntimeKit')
out.mkdir(exist_ok=True)
(out/'ui_display.h').write_text('#ifndef UI_DISPLAY_H\n#define UI_DISPLAY_H\n#define UI_SCREEN_W 240\n#define UI_SCREEN_H 240\n#endif\n')
Path('Examples/LiveDoor.uifstudio').write_bytes(plistlib.dumps(archive,fmt=plistlib.FMT_BINARY))
entries.sort(key=lambda pair:pair[0]['id'])
index=bytearray();body=bytearray();start=32+32*len(entries)
for e,r in entries:
    index.extend(struct.pack('<IBB5H4I',*[e[k] for k in ('id','kind','format','width','height','stride','advance','duration')],start+len(body),len(r),zlib.crc32(r),0))
    body.extend(r+bytes(-len(r)%4))
payload=index+body
src=struct.pack('<4sHH6I',b'UIF1',1,32,len(entries),32,start,32+len(payload),zlib.crc32(payload),0)+payload
buf=C.create_string_buffer(len(src))
n=c.uif_compile(src,len(src),buf,len(src))
assert n>0
data=buf.raw[:n]
header=['#ifndef UI_ASSETS_H','#define UI_ASSETS_H','#include <stdint.h>',f'#define UI_PACK_BYTES {n}u','#define UI_PACK_SUGGESTED_BASE 0x200000u']
for i,(e,_) in enumerate(entries):
    offset,length,crc,codec=struct.unpack_from('<4I',data,48+i*32)
    e.update(offset=offset,length=length,crc32=crc,codec=codec&255)
    if codec>>8:e.update(sharedWith=entries[(codec>>8)-1][0]['id'])
    header.append('#define UI_%s_%X 0x%xu'%(re.sub('[^0-9A-Z]','_',e['name'].upper()),e['id'],e['id']))
(out/'ui_assets.h').write_text('\n'.join(header+['#endif','']))
(out/'ui_assets.bin').write_bytes(data)
(out/'ui_assets.json').write_text(json.dumps(dict(version=2,totalBytes=n,originalBytes=len(src),capacity=6291456,baseAddress=2097152,entries=[e for e,_ in entries]),ensure_ascii=False,indent=2))
(out/'ui_fonts.json').write_text(json.dumps(slots,indent=2))
for is_header in (0,1):
    dst=C.create_string_buffer(16384)
    size=c.uif_pages((C.c_uint32*len(values))(*values),2,dst,16384,is_header)
    assert size>0
    (out/('ui_pages.h' if is_header else 'ui_pages.c')).write_bytes(dst.raw[:size])
for path in [*Path('Runtime').glob('*'),Path('Firmware/ui_pack.c'),Path('Firmware/ui_pack.h')]:
    assert path.read_bytes()==(Path('Sources/UIResourceCore/RuntimeFiles')/path.name).read_bytes()
    shutil.copy(path,out/path.name)
for name in ['link_receiver.c','link_receiver.h','link_port.example.c','link_wire.h','DeviceLink.md']:
    shutil.copy(Path('Sources/UIResourceCore/RuntimeFiles')/name,out/name)
shutil.copy(base/'NOTO-LICENSE.txt',out/'NOTO-LICENSE.txt')
print(len(entries),len(src),n)
