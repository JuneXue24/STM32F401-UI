#include "ui_pack.h"
#include <string.h>
static uint16_t u16(const uint8_t *b){return (uint16_t)((uint16_t)b[0]|((uint16_t)b[1]<<8));}
static uint32_t u32(const uint8_t *b){return (uint32_t)u16(b)|((uint32_t)u16(b+2)<<16);}
static int read_at(const ui_pack_t *p,uint32_t off,uint8_t *b,uint32_t len){if(!p||!p->read||!b||off>p->size||len>p->size-off)return UI_BAD;return p->read(p->ctx,off,b,len)==0?UI_OK:UI_IO;}
int ui_pack_open(ui_pack_t *p,ui_read_fn read,void *ctx,uint32_t capacity){uint8_t h[32];uint32_t count,start,size;if(!p||!read||capacity<32u)return UI_BAD;memset(p,0,sizeof(*p));if(read(ctx,0,h,32)!=0)return UI_IO;if(((memcmp(h,"UIF1",4)||u16(h+4)!=1)&&(memcmp(h,"UIF2",4)||u16(h+4)!=2))||u16(h+6)!=32||u32(h+12)!=32)return UI_BAD;count=u32(h+8);start=u32(h+16);size=u32(h+20);if(size>capacity||size<32||!count||count>(size-32)/32||start!=32+count*32||start>size)return UI_BAD;p->version=u16(h+4);p->read=read;p->ctx=ctx;p->count=count;p->size=size;p->capacity=capacity;p->data_offset=start;p->crc=u32(h+24);return UI_OK;}
static int valid(const ui_pack_t *p,const ui_entry_t *e) {
    uint32_t w,h,stride;
    if(!p||!e||e->kind<1||e->kind>6||e->format<1||e->format>3) return 0;
    w=e->width; h=e->height;
    if(!w||w>1024||!h||h>1024||e->offset<p->data_offset||e->offset>p->size||
       e->length>p->size-e->offset||e->offset%4) return 0;
    stride=e->format==UI_MONO1?(w+7)/8:w*(e->format==UI_RGB565?2:1);
    if(e->stride!=stride || (p->version==1 && (e->codec||e->shared))) return 0;
    switch(e->codec) {
    case UI_RAW: return e->length==stride*h;
    case UI_RLE: return e->format==UI_RGB565 && e->length>=4*(h+1)+3*h && e->length<stride*h;
    case UI_IDX4: return e->format==UI_RGB565 && e->length==32+((w+1)/2)*h;
    case UI_IDX8: return e->format==UI_RGB565 && e->length==512+w*h;
    case UI_ALPHA2: return e->format==UI_A8 && e->length==((w+3)/4)*h;
    case UI_ALPHA4: return e->format==UI_A8 && e->length==((w+1)/2)*h;
    default: return 0;
    }
}
static int entry(const ui_pack_t *p,uint32_t i,ui_entry_t *e){uint8_t b[32];int rc;if(!p||!e||i>=p->count)return UI_BAD;rc=read_at(p,32+i*32,b,32);if(rc)return rc;e->id=u32(b);e->kind=b[4];e->format=b[5];e->width=u16(b+6);e->height=u16(b+8);e->stride=u16(b+10);e->advance=u16(b+12);e->duration=u16(b+14);e->offset=u32(b+16);e->length=u32(b+20);e->crc=u32(b+24);e->codec=b[28];e->shared=u32(b+28)>>8;return valid(p,e)?UI_OK:UI_BAD;}
int ui_pack_find(const ui_pack_t *p,uint32_t id,ui_entry_t *e){uint32_t lo=0,hi,mid;int rc;if(!p||!e||!p->read)return UI_BAD;hi=p->count;while(lo<hi){mid=lo+(hi-lo)/2;rc=entry(p,mid,e);if(rc)return rc;if(e->id==id)return UI_OK;if(e->id<id)lo=mid+1;else hi=mid;}return UI_NOT_FOUND;}
static int decode_runs(const ui_pack_t *p,const ui_entry_t *e,uint16_t y,uint8_t *dst) {
    uint8_t tmp[60];
    uint32_t pos,end,x=0,i,n,k;
    if(read_at(p,e->offset+4u*y,tmp,8)) return UI_IO;
    pos=u32(tmp); end=u32(tmp+4);
    if(pos<4u*(e->height+1u)||pos>=end||end>e->length||(end-pos)%3||
       (!y && pos!=4u*(e->height+1u))||(y+1==e->height && end!=e->length)) return UI_BAD;
    while(pos<end) {
        n=end-pos; if(n>sizeof tmp)n=sizeof tmp;
        if(read_at(p,e->offset+pos,tmp,n)) return UI_IO;
        for(i=0;i<n;i+=3) {
            k=tmp[i];
            if(!k||x+k>e->width)return UI_BAD;
            while(k--){ dst[2*x]=tmp[i+1];dst[2*x+1]=tmp[i+2];++x; }
        }
        pos+=n;
    }
    return x==e->width?UI_OK:UI_BAD;
}

static int decode_index(const ui_pack_t *p,const ui_entry_t *e,uint16_t y,uint8_t *dst) {
    uint8_t palette[512];
    uint32_t n=e->codec==UI_IDX4?32:512;
    uint32_t step=n==32?(e->width+1u)/2:e->width;
    uint32_t i=e->width,v;
    if(read_at(p,e->offset,palette,n)||read_at(p,e->offset+n+y*step,dst,step)) return UI_IO;
    while(i--) {
        v=n==32?((dst[i/2]>>(i%2?0:4))&15):dst[i];
        dst[2*i]=palette[2*v]; dst[2*i+1]=palette[2*v+1];
    }
    return UI_OK;
}

int ui_pack_read_row(const ui_pack_t *p,const ui_entry_t *e,uint16_t y,uint8_t *dst,uint32_t capacity) {
    uint32_t bits,per,step,i,mask;
    if(!valid(p,e)||!dst||y>=e->height||capacity<e->stride)return UI_BAD;
    if(e->codec==UI_RAW)return read_at(p,e->offset+(uint32_t)y*e->stride,dst,e->stride);
    if(e->codec==UI_RLE)return decode_runs(p,e,y,dst);
    if(e->codec==UI_IDX4||e->codec==UI_IDX8)return decode_index(p,e,y,dst);
    bits=e->codec==UI_ALPHA2?2:4; per=8/bits; mask=(1u<<bits)-1;
    step=(e->width+per-1)/per;
    if(read_at(p,e->offset+y*step,dst,step))return UI_IO;
    i=e->width;
    while(i--) dst[i]=(uint8_t)(((dst[i/per]>>(8-bits-(i%per)*bits))&mask)*(255/mask));
    return UI_OK;
}
static uint32_t crc_update(uint32_t crc,const uint8_t *b,uint32_t n){uint32_t i,j;for(i=0;i<n;++i){crc^=b[i];for(j=0;j<8;++j)crc=(crc>>1)^((crc&1)?0xEDB88320u:0u);}return crc;}
int ui_pack_verify(const ui_pack_t *p,uint8_t *scratch,uint32_t cap){uint32_t off,n,crc=0xFFFFFFFFu,i,last=0,end,ec,pad;ui_entry_t e;int rc;if(!p||!p->read||!scratch||!cap)return UI_BAD;for(off=32;off<p->size;off+=n){n=p->size-off;if(n>cap)n=cap;rc=read_at(p,off,scratch,n);if(rc)return rc;crc=crc_update(crc,scratch,n);}if((crc^0xFFFFFFFFu)!=p->crc)return UI_BAD;end=p->data_offset;for(i=0;i<p->count;i++){rc=entry(p,i,&e);if(rc)return rc;if(i&&e.id<=last)return UI_BAD;
    last=e.id;
    if(e.shared) {
        ui_entry_t prev;
        if(e.shared>i)return UI_BAD;
        rc=entry(p,e.shared-1,&prev); if(rc)return rc;
        if(prev.shared||prev.offset!=e.offset||prev.length!=e.length||prev.crc!=e.crc||
           prev.width!=e.width||prev.height!=e.height||prev.format!=e.format||prev.codec!=e.codec)return UI_BAD;
        continue;
    }
    if(e.offset!=end)return UI_BAD;
    pad=(4-e.length%4)%4;end=e.offset+e.length;if(pad>p->size-end)return UI_BAD;end+=pad;ec=0xFFFFFFFFu;for(off=0;off<e.length;off+=n){n=e.length-off;if(n>cap)n=cap;rc=read_at(p,e.offset+off,scratch,n);if(rc)return rc;ec=crc_update(ec,scratch,n);}if((ec^0xFFFFFFFFu)!=e.crc)return UI_BAD;}return end==p->size?UI_OK:UI_BAD;}

static uint32_t blend_channel(uint32_t a, uint32_t fg, uint32_t bg) {
    return (fg * a + bg * (255u - a) + 127u) / 255u;
}

int ui_a8_row(const uint8_t *mask, uint16_t width, uint16_t fg, uint16_t bg,
              uint8_t *out, uint32_t capacity) {
    uint32_t i;
    if (!mask || !out || !width || capacity < 2u * width) return UI_BAD;
    for (i = 0; i < width; ++i) {
        uint32_t a = mask[i];
        uint32_t red = blend_channel(a, fg >> 11, bg >> 11);
        uint32_t green = blend_channel(a, (fg >> 5) & 63u, (bg >> 5) & 63u);
        uint32_t blue = blend_channel(a, fg & 31u, bg & 31u);
        uint32_t v = (red << 11) | (green << 5) | blue;
        out[2*i] = (uint8_t)(v >> 8);
        out[2*i+1] = (uint8_t)v;
    }
    return UI_OK;
}
