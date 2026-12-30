#include "ui_pages.h"
#include "ui_assets.h"
#include <stdio.h>
#include <assert.h>
#include <string.h>
static ui_rt_t ui;
static ui_pack_t pack;
static uint8_t lcd[240][480],bg[240][480];
static unsigned bytes,rows,busy;
static int rd(void *ctx,uint32_t off,uint8_t *out,uint32_t n) {
    FILE *f=ctx;
    return fseek(f,(long)off,SEEK_SET)||fread(out,1,n,f)!=n?-1:0;
}
static int send_row(void *ctx,uint16_t x,uint16_t y,uint16_t w,const uint8_t *data) {
    (void)ctx;
    assert(data && x+w<=240 && w && y<240);
    if(busy){busy--;return UI_QUEUE_FULL;}
    memcpy(lcd[y]+2*x,data,2*w);
    rows++;bytes+=2*w;
    return UI_OK;
}
static unsigned drain(void) {
    unsigned before=bytes,limit=100;
    int rc;
    do {
        unsigned n=rows;
        rc=ui_rt_flush(&ui,7);
        assert(rows-n<=7 && rc>=0 && --limit);
    }while(rc);
    return bytes-before;
}
static void reference(uint32_t id) {
    ui_entry_t e;
    assert(!ui_pack_find(&pack,id,&e));
    for(unsigned y=0;y<240;y++)assert(!ui_pack_read_row(&pack,&e,y,bg[y],480));
    assert(!memcmp(lcd,bg,sizeof lcd));
}
int main(int argc,char **argv) {
    FILE *f;
    assert(argc==2);
    f=fopen(argv[1],"rb");assert(f);
    assert(!ui_pack_open(&pack,rd,f,UI_PACK_BYTES));
    assert(!ui_pack_verify(&pack,ui.row,sizeof ui.row));
    assert(!ui_rt_init(&ui,&pack,ui_scenes,UI_SCENE_COUNT,send_row,NULL));
    assert(ui_rt_flush(&ui,0)==UI_BAD);
    assert(drain()==115200);
    reference(0x03000000);
    assert(ui_rt_pin(&ui,5)==UI_NOT_FOUND);
    assert(ui_rt_show(&ui,0x03000001)==UI_NOT_FOUND);
    assert(!ui_rt_time(&ui,9,58));
    busy=2;
    assert(ui_rt_flush(&ui,4)==UI_QUEUE_FULL && ui.y==10);
    assert(drain()==1680 && memcmp(lcd,bg,sizeof lcd));
    assert(!ui_rt_time(&ui,9,58)&&drain()==0);
    assert(ui_rt_time(&ui,24,0)==UI_BAD);
    assert(!ui_rt_key(&ui,UI_KEY_NEXT) && drain()==115200);
    reference(0x03000002);
    assert(!ui_rt_battery(&ui,100) && drain()==1344);
    assert(!ui_rt_battery(&ui,5) && drain()==1344);
    for(unsigned i=10;i<24;i++)assert(!memcmp(&lcd[i][404],&bg[i][404],48));
    assert(ui_rt_battery(&ui,101)==UI_BAD);
    assert(ui_rt_pin(&ui,13)==UI_BAD);
    assert(!ui_rt_pin(&ui,12) && drain()==4032);
    assert(!ui_rt_pin(&ui,0) && drain()==4032);
    for(unsigned i=170;i<184;i++)assert(!memcmp(lcd[i],bg[i],480));
    assert(!ui_rt_label(&ui,"开锁成功",UI_FONT_DEFAULT));
    assert(drain()==13824 && memcmp(lcd[212],bg[212],480));
    assert(ui_rt_label(&ui,"\xed\xa0\x80",UI_FONT_DEFAULT)==UI_BAD);
    assert(ui_rt_label(&ui,"\xf0\x9f",UI_FONT_DEFAULT)==UI_BAD);
    assert(ui_rt_label(&ui,"abcdefghijklmnopq",UI_FONT_DEFAULT)==UI_BAD);
    assert(ui_rt_label(&ui,"B",1)==UI_NOT_FOUND && !drain());
    for(unsigned slot=0;slot<2;slot++) {
        unsigned seen=0;
        assert(!ui_rt_label(&ui,"A",(uint16_t)slot));
        assert(drain()==13824);
        for(unsigned y=202;y<234;y++)for(unsigned x=12;x<228;x++) {
            unsigned v=lcd[y][2*x]*256u+lcd[y][2*x+1];
            if(v==0x52aa)seen++;
            else assert(v==0 || v==65535);
        }
        assert(seen>0);
    }
    assert(!ui_rt_label(&ui,"",UI_FONT_DEFAULT)&&drain()==13824);
    for(unsigned i=202;i<234;i++)assert(!memcmp(lcd[i],bg[i],480));
    assert(!ui_rt_key(&ui,UI_KEY_PREVIOUS)&&drain()==115200);
    reference(0x03000000);
    assert(!ui_rt_key(&ui,UI_KEY_PREVIOUS)&&drain()==115200);
    assert(!ui_rt_key(&ui,UI_KEY_HOME)&&drain()==115200);
    assert(ui_rt_key(&ui,0)==UI_BAD);
    printf("PASS scenes, partial updates, backpressure, UTF-8, two A8 sizes, PIN erase; host context %zu B\n",sizeof ui);
    fclose(f);return 0;
}
