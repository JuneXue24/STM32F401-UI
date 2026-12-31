#include "ui_smartlock.h"
#include "ui_assets.h"
#include "stm32f4xx.h"
#include "FreeRTOS.h"
#include "task.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

static uint8_t bin[UI_PACK_BYTES];
static unsigned rows,width,cs,dc,fail_dma,fail_touch,raw,edits,expected;
static unsigned errors,deleted,verified,allow,ticks,scans;
void W25Q64_ReadData(uint32_t a,uint32_t n,uint8_t *dst) {
    assert(a>=UI_PACK_SUGGESTED_BASE && a-UI_PACK_SUGGESTED_BASE<=sizeof bin);
    assert(n<=sizeof bin-(a-UI_PACK_SUGGESTED_BASE));
    memcpy(dst,bin+(a-UI_PACK_SUGGESTED_BASE),n);
}
void LCD_Address_Set(uint16_t x,uint16_t y,uint16_t end,uint16_t bottom) {
    assert(!cs && x<=end && end<240 && y==bottom && y<240);
    width=end+1-x;
    assert(width==240 || (width==144 && x==48 && y>=45 && y<65));
    dc=0;
}
void GPIO_SetBits(unsigned port,unsigned pin) {
    assert(port==GPIOB);
    if(pin==GPIO_Pin_14)dc=1;
    else { assert(pin==GPIO_Pin_12 && cs); cs=0; }
}
void GPIO_ResetBits(unsigned port,unsigned pin) {
    assert(port==GPIOB && pin==GPIO_Pin_12 && !cs && dc);
    cs=1;
}
ErrorStatus SPI2_DMA_Transfer(const uint8_t *data,uint32_t bytes) {
    assert(dc && cs && data && bytes==2*width);
    if(fail_dma)return ERROR;
    rows++;
    return SUCCESS;
}
uint8_t TouchKey_ReadData(uint8_t addr,uint8_t n,uint8_t *dst) {
    assert(addr==0xaa && n==2);
    scans++;
    if(fail_touch)return 1;
    dst[0]=(uint8_t)raw; dst[1]=(uint8_t)(raw>>8);
    return 0;
}
static void edit(void *ctx,unsigned key) {
    (void)ctx;
    if(key==UI_ACT_CLEAR)edits=0;
    else if(key==UI_ACT_DEL) { assert(edits); edits--; }
    else { assert(key==expected);edits++; }
}
static int verify(void *ctx,uint32_t page,unsigned action) {
    (void)ctx;
    assert(page==0x03000000u && action==UI_ACTION_03000000_03 && edits==6);
    verified++;
    return allow;
}
static void report(void *ctx,int code) { (void)ctx;assert(code==UI_IO);errors++; }
TickType_t xTaskGetTickCount(void) { return ticks; }
void vTaskDelay(TickType_t n) { ticks+=n; if(ticks>=12)fail_dma=1; }
void vTaskDelete(void *task) { assert(!task);deleted++; }
static int key(unsigned mask) {
    raw=0;
    assert(!ui_sl_sample() && !ui_sl_sample());
    raw=mask;
    assert(!ui_sl_sample());
    return ui_sl_sample();
}
static void flush(unsigned count) {
    int rc;
    rows=0;
    do { rc=ui_sl_flush(8);assert(rc==UI_PENDING||rc==UI_IDLE); }while(rc);
    assert(!cs && rows==count);
}
static unsigned poll(void *ctx) {
    (void)ctx;
    return ticks==0 ? UI_SL_CARD_ACCEPTED : 0;
}
int main(int argc,char **argv) {
    const unsigned masks[]={64,8,16,256,4,32,512,1,128,2048};
    ui_sl_hooks_t hooks={NULL,edit,verify,report};
    assert(argc==2 || argc==3);
    assert(ui_sl_event(UI_SL_FINGER_MATCH)==UI_BAD);
    FILE *f=fopen(argv[1],"rb");
    assert(f && fread(bin,1,sizeof bin,f)==sizeof bin);
    fclose(f);
    bin[99]^=1;
    assert(ui_sl_init(&hooks)==UI_BAD && !rows && !ui_sl_page());
    bin[99]^=1;
    assert(!ui_sl_init(&hooks));
    flush(240);
    if(argc==3 && !strcmp(argv[2],"home")) {
        assert(ui_sl_time(24,0)==UI_BAD && ui_sl_time(0,60)==UI_BAD);
        assert(!ui_sl_time(23,59) && ui_sl_battery(70)==UI_NOT_FOUND);
        assert(!key(16) && ui_sl_page()==0x03000003u);
        assert(ui_sl_battery(101)==UI_BAD && !ui_sl_battery(100));
        flush(240);
        raw=0;
        for(unsigned i=0;i<1499;i++)assert(!ui_sl_sample());
        assert(ui_sl_page()==0x03000003u);
        assert(!ui_sl_sample() && ui_sl_page()==0x03000002u);
        assert(!key(8) && ui_sl_page()==0x03000000u);
        expected=1;
        assert(!key(8) && edits==1);
        for(unsigned i=0;i<1000;i++)assert(!ui_sl_sample());
        assert(!key(8) && edits==2);
        for(unsigned i=0;i<1499;i++)assert(!ui_sl_sample());
        assert(edits==2 && ui_sl_page()==0x03000000u);
        assert(!ui_sl_sample() && !edits && ui_sl_page()==0x03000002u);
        assert(!ui_sl_sample() && !ui_sl_sample() && ui_sl_page()==0x03000002u);
        assert(!ui_sl_event(UI_SL_WIFI_ONLINE) && ui_sl_page()==0x03000005u);
        assert(!ui_sl_event(UI_SL_WIFI_OFFLINE) && ui_sl_page()==0x03000006u);
        assert(!ui_sl_event(UI_SL_PIN_REJECTED) && ui_sl_page()==0x03000004u);
        assert(!key(8) && ui_sl_page()==0x03000000u);
        puts("SmartHome: time, battery, network, retry, timeout boundary and held key passed");
        return 0;
    }
    raw=8;
    assert(!ui_sl_sample() && !ui_sl_sample() && ui_sl_page()==0x03000002u);
    assert(!key(16) && ui_sl_page()==0x03000003u);
    assert(!key(8) && ui_sl_page()==0x03000002u);
    assert(!key(8) && ui_sl_page()==0x03000000u);
    flush(240);
    for(expected=0;expected<10;expected++) {
        assert(!key(masks[expected]));
        assert(!ui_sl_sample() && !ui_sl_sample() && edits==1);
        flush(20);
        assert(!key(2) && !edits);
    }
    assert(key(1024)==UI_ACT_INCOMPLETE && !verified);
    expected=1;
    assert(!key(8));
    raw=3;
    assert(ui_sl_sample()==UI_BAD && !edits);
    assert(!key(8));
    fail_touch=1;
    assert(ui_sl_sample()==UI_IO && !edits);
    fail_touch=0;
    assert(!ui_sl_sample() && !ui_sl_sample() && !edits);
    assert(!key(8));
    raw=0;
    for(unsigned i=0;i<1500;i++)assert(!ui_sl_sample());
    assert(!edits);
    for(unsigned i=0;i<6;i++)assert(!key(8));
    assert(key(1024)==UI_ACT_DENIED && !edits && verified==1);
    allow=1;
    for(unsigned i=0;i<6;i++)assert(!key(8));
    assert(!key(1024) && !edits && verified==2 && ui_sl_page()==0x03000001u);
    assert(!ui_sl_home() && ui_sl_page()==0x03000002u);
    if(argc==3) {
        assert(!ui_sl_event(UI_SL_FINGER_REJECTED) && ui_sl_page()==0x03000000u);
        assert(!key(8) && edits==1);
        assert(ui_sl_event(UI_SL_WIFI_OFFLINE)==UI_NOT_FOUND && edits==1);
        assert(ui_sl_event(999)==UI_NOT_FOUND && edits==1);
        assert(!ui_sl_event(UI_SL_PIN_REJECTED) && !edits && verified==2);
        assert(!ui_sl_sample() && !ui_sl_sample() && !edits);
        assert(!key(8) && edits==1);
        assert(!ui_sl_event(UI_SL_FINGER_MATCH) && !edits && ui_sl_page()==0x03000001u);
        flush(240);
        assert(!ui_sl_event(UI_SL_VOICE_FINISHED) && ui_sl_page()==0x03000002u);
        assert(verified==2);
    } else {
        assert(ui_sl_event(UI_SL_FINGER_MATCH)==UI_NOT_FOUND);
    }
    fail_dma=1;
    assert(ui_sl_flush(1)==UI_IO && !cs);
    fail_dma=0;
    flush(240);
    scans=0;raw=0;
    ui_sl_task(&hooks);
    assert(deleted==1 && errors==1 && scans==1 && !cs);
    if(argc==3) {
        ui_sl_event_config_t config={hooks,poll};
        fail_dma=ticks=scans=0;
        ui_sl_event_task(&config);
        assert(deleted==2 && errors==2 && scans==1 && ui_sl_page()==0x03000001u);
        puts("EventFlow: mapped, unbound, unknown, same-page clear, release and task dispatch passed");
    }
    puts("SmartLock: Flash CRC, DMA, 12 keys, release, debounce, timeout, errors, verification and task loop passed");
    return 0;
}
