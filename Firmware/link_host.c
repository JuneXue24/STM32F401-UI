#include "include/UICompiler.h"
#include "link_wire.h"
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <stdlib.h>
#ifndef DL_TIMEOUT
#define DL_TIMEOUT 1500
#endif
typedef struct {
    int fd;
    uint32_t token,seq,retries;
    dl_parser_t rx;
} channel;
static int64_t now_ms(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC,&t);
    return (int64_t)t.tv_sec*1000+t.tv_nsec/1000000;
}
static int wait_io(int fd,short events,int64_t end) {
    struct pollfd p={fd,events,0};
    int64_t left;
    while((left=end-now_ms())>0) {
        int rc=poll(&p,1,(int)left);
        if(rc<0&&errno==EINTR)continue;
        if(!rc)return 0;
        if(rc<0||!(p.revents&events))return -1;
        return 1;
    }
    return 0;
}
static int request(channel *c,uint8_t op,uint32_t off,uint32_t arg,const uint8_t *data,unsigned n) {
    uint8_t frame[DL_MAX],buf[DL_MAX];
    unsigned len=dl_frame(frame,op,0,c->token,c->seq,off,arg,data,n);
    for(unsigned attempt=0;attempt<4;attempt++) {
        int64_t end=now_ms()+DL_TIMEOUT;
        unsigned pos=0;
        if(attempt)c->retries++;
        c->rx.used=0;
        while(pos<len) {
            if(wait_io(c->fd,POLLOUT,end)!=1)return -2;
            ssize_t k=write(c->fd,frame+pos,len-pos);
            if(k<0&&(errno==EAGAIN||errno==EINTR))continue;
            if(k<=0)return -2;
            pos+=(unsigned)k;
        }
        for(;;) {
            int ready=wait_io(c->fd,POLLIN,end);
            if(ready<0)return -2;
            if(!ready)break;
            ssize_t count=read(c->fd,buf,sizeof buf);
            if(count<0&&(errno==EAGAIN||errno==EINTR))continue;
            if(count<=0)return -2;
            for(ssize_t j=0;j<count;j++) {
                if(!dl_feed(&c->rx,buf[j]))continue;
                uint8_t *p=c->rx.data;
                if(p[4]!=(op|128u)||dl_get(p+8)!=c->token||dl_get(p+12)!=c->seq)continue;
                if(op!=DL_INFO && (dl_get(p+16)!=off||dl_get(p+20)!=arg))continue;
                if(p[5])return -100-p[5];
                if(dl_length(p)!=28+(op==DL_READ?arg:0))return -3;
                c->seq++;
                return 0;
            }
        }
    }
    return -4;
}
static int compare(channel *c,const uint8_t *src,uint32_t start,uint32_t end) {
    for(uint32_t pos=start;pos<end;pos+=256) {
        uint32_t n=end-pos<256?end-pos:256;
        int rc=request(c,DL_READ,pos,n,NULL,0);
        if(rc)return rc;
        if(memcmp(c->rx.data+24,src+pos,n))return 1;
    }
    return 0;
}
static int transfer(channel *c,int mode,const uint8_t *data,uint32_t size,uint32_t *base,
        uint32_t *span,dl_progress_fn progress,void *ctx) {
    int rc=request(c,DL_INFO,0,0,NULL,0);
    uint32_t start,capacity,skipped=0;
    uint8_t arm=mode==2;
    if(rc)return rc;
    start=dl_get(c->rx.data+16);capacity=dl_get(c->rx.data+20);
    if(start<0x200000u||start>=0x800000u||!capacity||capacity>0x800000u-start||
       ((capacity|start)&4095u))return -5;
    if(!mode){*base=start;*span=capacity;return 0;}
    if(*base!=start||*span!=capacity||size>capacity)return -5;
    rc=request(c,DL_BEGIN,start,size,&arm,1);
    if(rc)return rc;
    for(uint32_t i=0;i<size;i+=4096) {
        uint32_t end=size-i<4096?size:i+4096;
        if(progress && progress(ctx,i,size,skipped,c->retries))return -7;
        rc=compare(c,data,i,end);
        if(rc<0)return rc;
        if(!rc)skipped+=end-i;
        else {
            if(!arm)return -6;
            rc=request(c,DL_ERASE,i,0,NULL,0);
            if(rc)return rc;
            for(uint32_t pos=i;pos<end;pos+=256) {
                unsigned n=end-pos<256?end-pos:256;
                rc=request(c,DL_PAGE,pos,0,data+pos,n);
                if(rc)return rc;
            }
            rc=compare(c,data,i,end);
            if(rc)return rc<0?rc:-6;
        }
    }
    rc=request(c,DL_END,0,0,NULL,0);
    if(!rc&&progress)progress(ctx,size,size,skipped,c->retries);
    return rc;
}
/* mode: 0 identify, 1 verify only, 2 upload with readback. */
int dl_serial(const char *path,int baud,int mode,const uint8_t *data,uint32_t size,
        uint32_t *base,uint32_t *span,dl_progress_fn progress,void *ctx) {
    struct termios old,t;
    channel c={0};
    speed_t speed;
    int result;
    if(!path||!base||!span||mode<0||mode>2)return -3;
    if(mode && (!data||size>0x600000u||uif_validate(data,size)))return -8;
    switch(baud) {
        case 9600:speed=B9600;break;
        case 57600:speed=B57600;break;
        case 115200:speed=B115200;break;
        default:return -3;
    }
    c.fd=open(path,O_RDWR|O_NOCTTY|O_NONBLOCK);
    if(c.fd<0)return -1;
    if(tcgetattr(c.fd,&old)<0){close(c.fd);return -1;}
    if(ioctl(c.fd,TIOCEXCL)<0){close(c.fd);return -1;}
    t=old;
    cfmakeraw(&t);
    t.c_cflag&=~(CSIZE|PARENB|CSTOPB);
#ifdef CRTSCTS
    t.c_cflag&=~CRTSCTS;
#endif
    t.c_cflag|=CS8|CLOCAL|CREAD;
    t.c_cc[VMIN]=1;t.c_cc[VTIME]=0;
    if(cfsetispeed(&t,speed)||cfsetospeed(&t,speed)||tcsetattr(c.fd,TCSANOW,&t)||tcflush(c.fd,TCIOFLUSH))result=-1;
    else {
        c.token=arc4random()|1u;
        result=transfer(&c,mode,data,size,base,span,progress,ctx);
    }
    tcsetattr(c.fd,TCSANOW,&old);
    ioctl(c.fd,TIOCNXCL);
    close(c.fd);
    return result;
}
