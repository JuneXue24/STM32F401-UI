#include "ui_pages.h"
#include "ui_assets.h"
#include <stdio.h>
#include <assert.h>
#include <string.h>
static ui_rt_t ui;
static ui_pack_t pack;
static unsigned rows,bytes,partial,lit;
static int rd(void *ctx,uint32_t off,uint8_t *p,uint32_t n) {
    FILE *f=ctx;
    return fseek(f,(long)off,SEEK_SET)||fread(p,1,n,f)!=n?-1:0;
}
static int send_row(void *ctx,uint16_t x,uint16_t y,uint16_t width,const uint8_t *pixels) {
    (void)ctx;
    assert(x+width==UI_SCREEN_W && y<UI_SCREEN_H);
    if(partial) {
        assert(x==UI_SCREEN_W-60 && width==60 && y==UI_SCREEN_H-14+rows);
        for(unsigned i=0;i<width*2u;i+=2)
            if(pixels[i]==255 && pixels[i+1]==255)lit++;
    } else assert(!x && width==UI_SCREEN_W && y==rows);
    rows++;
    bytes+=width*2u;
    return UI_OK;
}
static void draw(void) {
    int rc;
    do { rc=ui_rt_flush(&ui,5);assert(rc>=0); }while(rc);
}
int main(int argc,char **argv) {
    assert(argc==2);
    FILE *f=fopen(argv[1],"rb");
    assert(f && !ui_pack_open(&pack,rd,f,UI_PACK_BYTES));
    assert(!ui_pack_verify(&pack,ui.row,sizeof ui.row));
    assert(!ui_rt_init(&ui,&pack,ui_scenes,UI_SCENE_COUNT,send_row,NULL));
    draw();
    assert(rows==UI_SCREEN_H && bytes==UI_SCREEN_W*UI_SCREEN_H*2);
    partial=1;rows=bytes=0;
    assert(!ui_rt_time(&ui,23,59));draw();
    assert(rows==14 && bytes==1680 && lit);
    assert(!ui_rt_time(&ui,23,59));draw();
    assert(rows==14);
    ui_scene_t invalid=ui_scenes[0];
    invalid.box[0].x++;
    assert(ui_rt_init(&ui,&pack,&invalid,1,send_row,NULL)==UI_BAD);
    printf("%dx%d full + lower-right clock (%u,%u), bounds passed; row=%zu B\n",
      UI_SCREEN_W,UI_SCREEN_H,UI_SCREEN_W-60,UI_SCREEN_H-14,sizeof ui.row);
    fclose(f);return 0;
}
