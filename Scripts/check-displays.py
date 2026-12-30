"""Generate independent RGB565 screen references and check compiled C99 layouts."""
from pathlib import Path
import ctypes as C,struct,zlib,subprocess,os,tempfile,shutil,plistlib,uuid,json,re
os.chdir(Path(__file__).resolve().parents[1])
cc=os.getenv('CC','cc')
tmp=tempfile.TemporaryDirectory()
root=Path(tmp.name)
lib=root/'display.so'
subprocess.run([cc,'-std=c99','-shared','-fPIC','-O2','Firmware/ui_pack.c','Firmware/compiler.c','Firmware/pages.c','-o',str(lib)],check=True)
c=C.CDLL(str(lib))
c.uif_compile.argtypes=[C.c_char_p,C.c_uint32,C.c_void_p,C.c_uint32]
c.uif_pages.argtypes=[C.c_void_p,C.c_uint32,C.c_void_p,C.c_uint32,C.c_int]
src=Path('Examples/default')
b=(src/'ui_assets.bin').read_bytes()
original={e['id']:e for e in json.load(open(src/'ui_assets.json'))['entries']}
def payload(e):return b[e['offset']:e['offset']+e['length']]
def run(w,h,target):
    out=root/target
    shutil.copytree('Examples/RuntimeKit',out)
    project=plistlib.load(open('Examples/Door.uifstudio','rb'))
    project.update(version=6,active=0x03000000,nextPage=0x03000001)
    sheet=project['sheets'][0]
    project['sheets']=[sheet]
    ink=bytes(w*h)
    sheet['title']='Ready'
    project['inkChecks']=[zlib.crc32(ink)]
    fields=[(w-60,h-14,60,14),(0,0,48,14),(0,0,120,14),(0,0,120,24)]
    values=[sheet['id']]
    content=dict(background=8,target=target,ink=ink,showInk=True,layers=[],live=[])
    sheet['content']=content
    for i,(x,y,width,height) in enumerate(fields):
        values+=([x,y,width,height,65535] if not i else [0]*5)
        content['live'].append(dict(enabled=i==0,x=x,y=y,width=width,height=height,color=1))
    canvas=bytearray(b'\x10\xc5'*(w*h))
    def draw(uid,x,y,width,height,tint):
        e=original[uid]
        assert e['format']==1
        mask=payload(e)
        label='%s-%s-%s-%s'%(target,uid,x,y)
        content['layers'].append(dict(id=str(uuid.uuid5(uuid.NAMESPACE_URL,label)),source=uid,x=x,y=y,width=width,height=height,visible=True,tint=tint))
        for j in range(height):
            for i in range(width):
                a=i*e['width']//width
                if mask[j*e['height']//height*e['stride']+a//8]&(128>>(a%8)):
                    start=2*((y+j)*w+x+i)
                    canvas[start:start+2]=b'\x4e\xfa' if tint==9 else b'\xff\xff'
    side=48 if min(w,h)<200 else 80
    draw(65536,(w-side)//2,(h-side)//2-16,side,side,9)
    for i,ch in enumerate("已上锁"):
        draw(0x20000000+ord(ch),w//2-38+26*i,(h+side)//2-10,24,24,1)
    page=dict(id=sheet['id'],kind=4,format=3,width=w,height=h,stride=w*2,advance=0,duration=0,name='Ready',category='自定义页面')
    items=[(dict(e),payload(e)) for e in original.values() if e['kind']==1]+[(page,canvas)]
    items.sort(key=lambda x:x[0]['id'])
    table=bytearray();body=bytearray()
    start=32+32*len(items)
    for e,r in items:
        table+=struct.pack('<IBB5H4I',*[e[k] for k in ['id','kind','format','width','height','stride','advance','duration']],start+len(body),len(r),zlib.crc32(r),0)
        body+=r+bytes(-len(r)%4)
    data=table+body
    raw=struct.pack('<4sHH6I',b'UIF1',1,32,len(items),32,start,32+len(data),zlib.crc32(data),0)+data
    buf=C.create_string_buffer(len(raw))
    n=c.uif_compile(raw,len(raw),buf,len(raw))
    assert n>0
    result=buf.raw[:n]
    (out/'ui_assets.bin').write_bytes(result)
    header=['#ifndef UI_ASSETS_H','#define UI_ASSETS_H','#include <stdint.h>',f'#define UI_PACK_BYTES {n}u','#define UI_PACK_SUGGESTED_BASE 0x200000u']
    for i,(e,_) in enumerate(items):
        offset,length,crc,codec=struct.unpack_from('<4I',result,48+i*32)
        e.update(offset=offset,length=length,crc32=crc,codec=codec&255)
        if codec>>8:e['sharedWith']=items[(codec>>8)-1][0]['id']
        header.append('#define UI_%s_%X 0x%xu'%(re.sub('[^0-9A-Z]','_',e['name'].upper()),e['id'],e['id']))
    (out/'ui_assets.h').write_text('\n'.join(header+['#endif','']))
    (out/'ui_assets.json').write_text(json.dumps(dict(version=2,totalBytes=n,capacity=6291456,baseAddress=2097152,entries=[e for e,_ in items],originalBytes=len(raw)),ensure_ascii=False,indent=2))
    (out/'ui_fonts.json').write_text('[]')
    (out/'ui_display.h').write_text(f'#ifndef UI_DISPLAY_H\n#define UI_DISPLAY_H\n#define UI_SCREEN_W {w}\n#define UI_SCREEN_H {h}\n#endif\n')
    for flag in [0,1]:
        code=C.create_string_buffer(16384)
        size=c.uif_pages((C.c_uint32*21)(*values),1,code,16384,flag)
        assert size>0
        (out/('ui_pages.h' if flag else 'ui_pages.c')).write_bytes(code.raw[:size])
    subprocess.run([cc,'-std=c99','-Wall','-Wextra','-Werror','-I'+str(out),*[str(out/f) for f in ('ui_pages.c','ui_runtime.c','ui_pack.c')],'Scripts/display-test.c','-o',str(root/'test')],check=True)
    subprocess.run([str(root/'test'),str(out/'ui_assets.bin')],check=True)
    if target=='landscape':
        ref=Path('Examples/WideKit')
        if os.environ.get('WRITE_FIXTURE')=='1':
            shutil.copytree(out,ref,dirs_exist_ok=True)
            Path('Examples/WideDoor.uifstudio').write_bytes(plistlib.dumps(project,fmt=plistlib.FMT_BINARY))
        assert result==(ref/'ui_assets.bin').read_bytes()
for config in [(240,240,'smartLock'),(128,160,'smallPortrait'),(160,128,'smallLandscape'),(240,320,'portrait'),(320,240,'landscape')]:run(*config)
