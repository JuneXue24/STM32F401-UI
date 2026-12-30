#include "link_receiver.h"
#include <string.h>
#define BASE 0x200000u
#define SPAN 0x10000u
static dl_receiver_t receiver;
static uint8_t flash[SPAN];
static unsigned erases,pages,violations;
static int enabled,corrupt;
static int allowed(uint32_t addr,uint32_t n) {
    if(addr<BASE||addr>=BASE+SPAN||n>BASE+SPAN-addr){violations++;return 0;}
    return 1;
}
static int rd(void *ctx,uint32_t addr,uint8_t *b,uint32_t n) {
    (void)ctx;
    if(!allowed(addr,n))return -1;
    memcpy(b,flash+addr-BASE,n);return 0;
}
static int erase(void *ctx,uint32_t addr) {
    (void)ctx;
    if(!allowed(addr,4096)||addr%4096)return -1;
    memset(flash+addr-BASE,255,4096);erases++;return 0;
}
static int program(void *ctx,uint32_t addr,const uint8_t *b,uint32_t n) {
    (void)ctx;
    if(!allowed(addr,n)||n>256-addr%256)return -1;
    for(unsigned i=0;i<n;i++)flash[addr-BASE+i]&=b[i];
    if(corrupt){flash[addr-BASE]^=1;corrupt=0;}
    pages++;return 0;
}
static int arm(void *ctx){(void)ctx;return enabled;}
int reset(unsigned start,unsigned len) {
    dl_flash_t io={NULL,rd,erase,program,arm};
    return dl_receiver_init(&receiver,&io,start,len);
}
int received(unsigned char byte,uint8_t *reply) {
    unsigned n=dl_receive(&receiver,byte);
    if(n)memcpy(reply,receiver.reply,n);
    return (int)n;
}
void permit(int v){enabled=v;}
void flip(void){corrupt=1;}
unsigned stats(int i){return i==0?erases:i==1?pages:violations;}
