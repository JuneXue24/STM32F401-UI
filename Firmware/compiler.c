/* Desktop only. Link just ui_pack.c on the MCU. */
#include "include/UICompiler.h"
#include "ui_pack.h"
#include <stdlib.h>
#include <string.h>

typedef struct { const uint8_t *data; uint32_t size; } memory;
static int rd(void *ctx,uint32_t off,uint8_t *dst,uint32_t n) {
    memory *m=ctx;
    if(off>m->size||n>m->size-off)return -1;
    memcpy(dst,m->data+off,n);
    return 0;
}
static uint32_t get(const uint8_t *a) {
    return a[0]|((uint32_t)a[1]<<8)|((uint32_t)a[2]<<16)|((uint32_t)a[3]<<24);
}
static void put(uint8_t *a,uint32_t v) {
    for(unsigned i=0;i<4;i++)a[i]=(uint8_t)(v>>(8*i));
}
static uint32_t crc(const uint8_t *a,uint32_t n) {
    uint32_t c=0xffffffffu;
    while(n--) {
        c^=*a++;
        for(int i=0;i<8;i++)c=(c>>1)^((c&1)?0xedb88320u:0u);
    }
    return ~c;
}
static uint32_t align4(uint32_t n) { return (n+3u)&~3u; }

/* Validate all offsets and checksums, then exercise every encoded row.
   When a UIF1 original is supplied, compare each decoded row to its source. */
static int check(const uint8_t *data,uint32_t size,const uint8_t *original) {
    memory m={data,size};
    ui_pack_t p;
    ui_entry_t e;
    uint8_t buf[2048];
    if(!data||ui_pack_open(&p,rd,&m,size)||p.size!=size||ui_pack_verify(&p,buf,sizeof buf))return -1;
    for(uint32_t i=0;i<p.count;i++) {
        const uint8_t *record=data+32+i*32;
        if(ui_pack_find(&p,get(record),&e))return -1;
        if(!original && !e.codec)continue;
        const uint8_t *src=original?original+get(original+32+i*32+16):NULL;
        for(uint16_t y=0;y<e.height;y++) {
            if(ui_pack_read_row(&p,&e,y,buf,sizeof buf))return -1;
            if(src && memcmp(src+y*e.stride,buf,e.stride))return -1;
        }
    }
    return 0;
}
int uif_validate(const uint8_t *data,uint32_t size) { return check(data,size,NULL); }

static uint32_t runs(const uint8_t *src,unsigned w,unsigned h,uint8_t *out,uint32_t limit) {
    uint32_t pos=4*(h+1);
    if(pos>=limit)return 0;
    for(unsigned y=0;y<h;y++) {
        put(out+4*y,pos);
        for(unsigned x=0;x<w;) {
            unsigned n=1;
            while(x+n<w && n<255 && !memcmp(src,src+2*n,2))n++;
            if(pos+3>=limit)return 0;
            out[pos++]=(uint8_t)n;
            out[pos++]=src[0];out[pos++]=src[1];
            x+=n;src+=2*n;
        }
    }
    put(out+4*h,pos);
    return pos;
}
static uint32_t indexed(const uint8_t *src,unsigned w,unsigned h,uint8_t *out,
                        uint32_t limit,unsigned colors) {
    unsigned stride=colors==16?(w+1)/2:w;
    unsigned len=2*colors+stride*h;
    if(len>=limit)return 0;
    int16_t table[65536];
    memset(table,0xff,sizeof table);
    memset(out,0,len);
    unsigned count=0;
    for(unsigned y=0;y<h;y++) {
        uint8_t *row=out+2*colors+y*stride;
        for(unsigned x=0;x<w;x++,src+=2) {
            unsigned c=src[0]*256u+src[1];
            if(table[c]<0) {
                if(count==colors)return 0;
                memcpy(out+2*count,src,2);
                table[c]=(int16_t)count++;
            }
            if(colors==16)row[x/2]|=(uint8_t)(table[c]<<(x%2?0:4));
            else row[x]=(uint8_t)table[c];
        }
    }
    return len;
}
static uint32_t alpha(const uint8_t *src,unsigned w,unsigned h,uint8_t *out,
                      uint32_t limit,unsigned bits) {
    unsigned per=8/bits,step=(w+per-1)/per,factor=255/((1u<<bits)-1);
    if(step*h>=limit)return 0;
    memset(out,0,step*h);
    for(unsigned y=0;y<h;y++)for(unsigned x=0;x<w;x++,src++) {
        if(*src%factor)return 0;
        out[y*step+x/per]|=(uint8_t)((*src/factor)<<(8-bits-(x%per)*bits));
    }
    return step*h;
}

uint32_t uif_compile(const uint8_t *src,uint32_t size,uint8_t *dst,uint32_t capacity) {
    if(!src||!dst||capacity<size||size<32||memcmp(src,"UIF1",4)||check(src,size,NULL))return 0;
    uint32_t count=get(src+8),pos=get(src+16),largest=1;
    if(count>0xffffff)return 0;
    for(uint32_t i=0;i<count;i++) {
        uint32_t n=get(src+32+i*32+20);
        if(n>largest)largest=n;
    }
    uint8_t *tmp=malloc(largest);
    if(!tmp)return 0;
    memcpy(dst,src,pos);
    dst[3]='2';dst[4]=2;
    for(uint32_t i=0;i<count;i++) {
        uint8_t *r=dst+32+i*32;
        const uint8_t *raw=src+get(r+16);
        unsigned w=r[6]+256u*r[7],h=r[8]+256u*r[9];
        uint32_t best=get(r+20),n;
        memcpy(dst+pos,raw,best);
        put(r+28,0);
        for(unsigned mode=1;mode<=5;mode++) {
            if(r[5]==UI_RGB565 && mode==UI_RLE)n=runs(raw,w,h,tmp,best);
            else if(r[5]==UI_RGB565 && (mode==UI_IDX4||mode==UI_IDX8))
                n=indexed(raw,w,h,tmp,best,mode==UI_IDX4?16:256);
            else if(r[5]==UI_A8 && mode>=UI_ALPHA2)
                n=alpha(raw,w,h,tmp,best,mode==UI_ALPHA2?2:4);
            else continue;
            if(n && align4(n)<align4(best)) {
                memcpy(dst+pos,tmp,n);best=n;r[28]=(uint8_t)mode;
            }
        }
        put(r+16,pos);put(r+20,best);put(r+24,crc(dst+pos,best));
        for(uint32_t j=0;j<i;j++) {
            const uint8_t *prior=dst+32+j*32;
            if(get(prior+28)!=r[28]||memcmp(prior+5,r+5,5)||memcmp(prior+20,r+20,8))continue;
            uint32_t offset=get(prior+16);
            if(!memcmp(dst+offset,dst+pos,best)) {
                put(r+16,offset);put(r+28,r[28]|((j+1)<<8));break;
            }
        }
        if(get(r+16)==pos) {
            memset(dst+pos+best,0,align4(best)-best);
            pos+=align4(best);
        }
    }
    free(tmp);
    put(dst+20,pos);put(dst+24,crc(dst+32,pos-32));
    return check(dst,pos,src)?0:pos;
}

uint32_t uif_dirty(const uint8_t *prev,const uint8_t *next) {
    uint32_t left=240,top=240,right=0,bottom=0;
    if (!prev) return 0xefef0000u;
    for (uint32_t y=0;y<240;y++) {
        if (!memcmp(prev+y*480,next+y*480,480)) continue;
        if (y<top) top=y;
        bottom=y;
        for (uint32_t x=0;x<240;x++) {
            uint32_t p=y*480+2*x;
            if (prev[p]!=next[p] || prev[p+1]!=next[p+1]) {
                if (x<left) left=x;
                if (x>right) right=x;
            }
        }
    }
    if (left==240) return 0xffffu;
    return left|(top<<8)|((right-left)<<16)|((bottom-top)<<24);
}
