#include "link_receiver.h"

int dl_receiver_init(dl_receiver_t *r,const dl_flash_t *io,uint32_t base,uint32_t span) {
    if(!r)return -1;
    memset(r,0,sizeof *r);
    if(!io||!io->read||!io->erase4k||!io->program||!io->enabled||
       base<0x200000u||base>=0x800000u||!span||span>0x800000u-base||
       (base&4095u)||(span&4095u))return -1;
    r->io=*io;r->base=base;r->span=span;
    return 0;
}
static int execute(dl_receiver_t *r,const uint8_t *p,unsigned *response) {
    unsigned op=p[4],n=dl_length(p)-28;
    uint32_t off=dl_get(p+16),arg=dl_get(p+20),addr;
    dl_flash_t *io=&r->io;
    if(op==DL_BEGIN) {
        if(off!=r->base||arg<32||arg>r->span||n!=1||p[24]>1)return DL_RANGE;
        if(p[24]&&!io->enabled(io->ctx))return DL_DENIED;
        r->active=1;r->writing=p[24];r->total=arg;r->cursor=r->sector_end=0;
        return 0;
    }
    if(!r->active)return DL_ORDER;
    if(op==DL_END) {r->active=0;return 0;}
    if(off>=r->total)return DL_RANGE;
    addr=r->base+off;
    if(op==DL_READ) {
        if(!arg||arg>256||arg>r->total-off||n)return DL_RANGE;
        if(io->read(io->ctx,addr,r->scratch,arg))return DL_FLASH;
        *response=arg;return 0;
    }
    if(!r->writing||!io->enabled(io->ctx))return DL_DENIED;
    if(op==DL_ERASE) {
        if((off&4095u)||n||arg||4096u>r->span-off)return DL_RANGE;
        if(io->erase4k(io->ctx,addr))return DL_FLASH;
        r->cursor=off;r->sector_end=off+4096u;
        if(r->sector_end>r->total)r->sector_end=r->total;
        return 0;
    }
    if(op==DL_PAGE) {
        if(!n||arg||off!=r->cursor||off>=r->sector_end||n>r->sector_end-off||
           n>256u-(off&255u))return DL_RANGE;
        if(io->program(io->ctx,addr,p+24,n))return DL_FLASH;
        r->cursor+=n;return 0;
    }
    return DL_INVALID;
}
unsigned dl_receive(dl_receiver_t *r,uint8_t byte) {
    const uint8_t *p;
    uint32_t token,seq,hash,off,arg;
    unsigned len=0;
    int status;
    if(!r||!r->span||!dl_feed(&r->parser,byte))return 0;
    p=r->parser.data;
    token=dl_get(p+8);seq=dl_get(p+12);hash=dl_get(p+dl_length(p)-4);
    off=dl_get(p+16);arg=dl_get(p+20);
    if(!token||p[5]||p[4]>DL_END||!p[4])return 0;
    if(p[4]==DL_INFO) {
        if(seq||dl_length(p)!=28)return 0;
        r->token=token;r->sequence=0;r->active=0;r->writing=0;
        off=r->base;arg=r->span;status=0;
    } else {
        if(token!=r->token)return 0;
        if(seq==r->sequence && hash==r->request_crc)return r->reply_size;
        if(!seq||seq!=r->sequence+1u||((p[4]==DL_BEGIN)!=(seq==1u)))return 0;
        status=execute(r,p,&len);
        if(status)r->active=0;
        r->sequence=seq;
    }
    r->request_crc=hash;
    r->reply_size=dl_frame(r->reply,(uint8_t)(p[4]|128u),(uint8_t)status,
                           token,seq,off,arg,r->scratch,len);
    return r->reply_size;
}
