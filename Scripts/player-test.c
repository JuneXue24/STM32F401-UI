#include "ui_player.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

typedef struct {
    uint8_t pixels[240][480];
    unsigned busy,accepted,attempts,bytes;
} lcd_t;
static lcd_t lcd;
static ui_player_t player;
static int rd(void *ctx,uint32_t off,uint8_t *dst,uint32_t len) {
    FILE *f=ctx;
    return fseek(f,(long)off,SEEK_SET)||fread(dst,1,len,f)!=len?-1:0;
}
static int submit(void *ctx,uint16_t x,uint16_t y,uint16_t w,const uint8_t *rgb) {
    lcd_t *s=ctx;
    assert(w>0 && x+w<=240 && y<240);
    if(++s->attempts%7==1){s->busy++;return UI_PLAY_BUSY;}
    memcpy(&s->pixels[y][2*x],rgb,2*w);
    s->accepted++;
    s->bytes+=2*w;
    return UI_OK;
}
static int tick(uint32_t now) {
    unsigned before=lcd.accepted;
    int rc=ui_player_tick(&player,now,8);
    assert(lcd.accepted-before<=8);
    return rc;
}
static void run(const ui_pack_t *p,const ui_pack_t *ref,int loop) {
    uint8_t buf[480];
    ui_entry_t f;
    uint32_t t=0xffffff00u;
    memset(&lcd,0,sizeof lcd);
    memset(&lcd.pixels,0xaa,sizeof lcd.pixels);
    assert(!ui_player_start(&player,p,submit,&lcd,loop));
    assert(ui_player_tick(&player,t,0)==UI_BAD);
    for(unsigned i=0;i<(loop?24u:12u);i++) {
        unsigned id=i%12,prior=lcd.bytes;
        assert(!ui_pack_find(ref,0x40000u+id,&f));
        int rc=0;
        unsigned tries=0;
        do {
            rc=tick(t);
            assert(rc==UI_OK||rc==UI_PLAY_BUSY);
            assert(++tries<1000);
        } while(player.due!=t+f.duration);
        assert(player.index==id);
        for(unsigned row=0;row<240;row++) {
            assert(!ui_pack_read_row(ref,&f,(uint16_t)row,buf,sizeof buf));
            assert(!memcmp(buf,lcd.pixels[row],480));
        }
        if(id==11)assert(lcd.bytes==prior);
        prior=lcd.bytes;
        assert(!tick(t+f.duration-1) && lcd.bytes==prior);
        t+=f.duration;
    }
    if(!loop) {
        assert(tick(t)==UI_PLAY_DONE && tick(t+1)==UI_PLAY_DONE);
        assert(t-0xffffff00u==2680);
    }
    assert(lcd.busy && lcd.bytes<115200u*12u*(1u+loop));
    printf("loops=%d LCD bytes=%u busy retries=%u, all pixels and durations match\n",loop+1,lcd.bytes,lcd.busy);
}
int main(int argc,char **argv) {
    ui_pack_t p,ref;
    uint8_t buf[480];
    assert(argc==3);
    FILE *f=fopen(argv[1],"rb"),*g=fopen(argv[2],"rb");
    assert(f && g);
    assert(!ui_pack_open(&p,rd,f,6291456) && !ui_pack_verify(&p,buf,sizeof buf));
    assert(!ui_pack_open(&ref,rd,g,6291456) && p.count==12);
    assert(ui_player_start(&player,&ref,submit,&lcd,0)==UI_BAD);
    run(&p,&ref,0);
    run(&p,&ref,1);
    fclose(f);fclose(g);
    return 0;
}
