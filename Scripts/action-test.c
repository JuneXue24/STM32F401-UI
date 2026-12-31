#include "ui_bindings.h"
#include "ui_assets.h"
#include <stdio.h>
#include <assert.h>
#include <string.h>

static ui_actions_t flow;
static ui_rt_t ui;
static ui_pack_t pack;
static unsigned rows,blocked,checks;
static uint16_t centers[6];
static int read_file(void *ctx,uint32_t off,uint8_t *p,uint32_t n) {
    FILE *file=ctx;
    return fseek(file,(long)off,SEEK_SET)||fread(p,1,n,file)!=n?-1:0;
}
static int send_row(void *ctx,uint16_t x,uint16_t y,uint16_t width,const uint8_t *pixels) {
    assert(ctx==&flow && x+width<=240 && y<240);
    if(blocked) { blocked=0; return UI_QUEUE_FULL; }
    if(width!=240)assert(width==144 && x==48 && y>=45 && y<65);
    if(y==55)for(unsigned i=0;i<6;i++) {
        unsigned offset=2*(60+24*i-x);
        assert(offset+1<2u*width);
        centers[i]=(uint16_t)(pixels[offset]*256u+pixels[offset+1]);
    }
    rows++;
    return UI_OK;
}
static void draw(unsigned expected) {
    int rc;
    rows=0;
    do { rc=ui_rt_flush(&ui,7);assert(rc==UI_PENDING || rc==UI_IDLE); }while(rc);
    assert(rows==expected);
}
static int decision(void *ctx,uint32_t page,unsigned action) {
    assert(page==0x03000000u && action==UI_ACTION_03000000_03);
    checks++;
    return *(int *)ctx;
}
static int input(unsigned key) {
    return ui_actions_key(&flow,UI_ACTION_03000000_03,key,NULL,NULL);
}
static int press(unsigned action) {
    return ui_actions_key(&flow,action,UI_ACT_PRESS,NULL,NULL);
}
static void digits(unsigned n) {
    for(unsigned i=0;i<n;i++)assert(input(i)==UI_OK);
}
int main(int argc,char **argv) {
    int answer=-1;
    assert(argc==2);
    FILE *f=fopen(argv[1],"rb");
    assert(f && !ui_pack_open(&pack,read_file,f,UI_PACK_BYTES));
    assert(!ui_pack_verify(&pack,ui.row,sizeof ui.row));
    assert(!ui_actions_init(&flow,&ui,&pack,send_row,&flow));
    assert(flow.page==0x03000002u);
    draw(240);
    assert(input(1)==UI_NOT_FOUND);
    assert(!press(UI_ACTION_03000002_03));
    assert(flow.page==0x03000000u);
    draw(240);
    uint16_t empty=centers[0];
    assert(press(UI_ACTION_03000002_03)==UI_NOT_FOUND);
    assert(input(UI_ACT_PRESS)==UI_BAD);
    assert(input(UI_ACT_OK)==UI_ACT_INCOMPLETE);
    digits(2);
    blocked=1;
    assert(ui_rt_flush(&ui,1)==UI_QUEUE_FULL);
    draw(20);
    assert(centers[0]==20218 && centers[1]==20218 && centers[2]==empty);
    assert(!input(UI_ACT_DEL));
    draw(20);
    assert(centers[0]==20218 && centers[1]==empty);
    assert(!input(UI_ACT_CLEAR));
    digits(6);
    assert(input(9)==UI_ACT_LIMIT);
    assert(input(UI_ACT_OK)==UI_ACT_DENIED && !flow.entered);
    draw(20);
    assert(centers[0]==empty);
    digits(6);
    assert(ui_actions_key(&flow,UI_ACTION_03000000_03,UI_ACT_OK,decision,&answer)==UI_ACT_DENIED);
    assert(!flow.entered && flow.page==0x03000000u);
    answer=1;
    digits(6);
    assert(!ui_actions_key(&flow,UI_ACTION_03000000_03,UI_ACT_OK,decision,&answer));
    assert(!flow.entered && checks==2 && flow.page==0x03000001u);
    draw(240);
    assert(!press(UI_ACTION_03000001_05));
    assert(!press(UI_ACTION_03000002_04) && flow.page==0x03000003u);
    assert(!press(UI_ACTION_03000003_04) && flow.page==0x03000002u);
    assert(!ui_actions_nav(&flow,UI_KEY_NEXT));
    digits(3);
    assert(!ui_actions_nav(&flow,UI_KEY_HOME) && !flow.entered);
    assert(!ui_actions_nav(&flow,UI_KEY_PREVIOUS) && flow.page==0x03000003u);
    draw(240);
    fclose(f);
    printf("C99 actions passed: routes, PIN overlay, retry, verification, stale events, navigation; state=%zu B\n",sizeof flow);
    return 0;
}
