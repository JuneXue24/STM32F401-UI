#ifndef UIF_LINK_WIRE_H
#define UIF_LINK_WIRE_H
#include <stdint.h>
#include <string.h>
#define DL_MAX 284u
enum { DL_INFO=1,DL_BEGIN,DL_READ,DL_ERASE,DL_PAGE,DL_END };
enum { DL_DENIED=1,DL_RANGE,DL_ORDER,DL_FLASH,DL_INVALID };
static inline uint32_t dl_get(const uint8_t *p) {
    return p[0]|((uint32_t)p[1]<<8)|((uint32_t)p[2]<<16)|((uint32_t)p[3]<<24);
}
static inline void dl_set(uint8_t *p,uint32_t v) {
    unsigned i;
    for(i=0;i<4;i++)p[i]=(uint8_t)(v>>(8*i));
}
static inline uint32_t dl_crc(const uint8_t *p,unsigned len) {
    uint32_t v=0xffffffffu;
    unsigned i;
    while(len--) {
        v^=*p++;
        for(i=0;i<8;i++)v=(v>>1)^((v&1)?0xedb88320u:0u);
    }
    return ~v;
}
static inline unsigned dl_length(const uint8_t *p) {return 28u+p[6]+256u*p[7];}
static inline unsigned dl_frame(uint8_t *out,uint8_t op,uint8_t status,uint32_t token,
        uint32_t sequence,uint32_t offset,uint32_t arg,const uint8_t *payload,unsigned n) {
    if(n>256 || (n && !payload))return 0;
    memcpy(out,"UDL1",4);out[4]=op;out[5]=status;out[6]=(uint8_t)n;out[7]=(uint8_t)(n>>8);
    dl_set(out+8,token);dl_set(out+12,sequence);dl_set(out+16,offset);dl_set(out+20,arg);
    if(n)memcpy(out+24,payload,n);
    dl_set(out+24+n,dl_crc(out,24+n));
    return 28+n;
}
typedef struct {uint8_t data[DL_MAX]; unsigned used;} dl_parser_t;
/* Consume one byte. A complete frame remains available until the next call. */
static inline int dl_feed(dl_parser_t *p,uint8_t b) {
    unsigned n;
    if(p->used>=DL_MAX)p->used=0;
    p->data[p->used++]=b;
    for(;;) {
        if(!p->used)return 0;
        if(!memcmp(p->data,"UDL1",p->used<4?p->used:4)) {
            if(p->used<8)return 0;
            n=dl_length(p->data);
            if(n<=DL_MAX) {
                if(p->used<n)return 0;
                if(p->used==n && dl_get(p->data+n-4)==dl_crc(p->data,n-4)) {
                    p->used=0;return 1;
                }
            }
        }
        p->used--;
        memmove(p->data,p->data+1,p->used);
    }
}
#endif
