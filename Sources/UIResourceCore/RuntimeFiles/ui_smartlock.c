#include "ui_smartlock.h"
#include "ui_assets.h"
#if defined(__CC_ARM)
#include "dma.h"
#include "CY8CMBR3116.h"
#else
/* Avoid pulling the ARMCC-only RTOS port through lcd.h -> usart1.h -> main.h. */
#include "stm32f4xx.h"
#define LCD_W 240
#define LCD_H 240
#define LCD_DC_DATA GPIO_SetBits(GPIOB,GPIO_Pin_14)
#define LCD_CS_L GPIO_ResetBits(GPIOB,GPIO_Pin_12)
#define LCD_CS_H GPIO_SetBits(GPIOB,GPIO_Pin_12)
#define BUTTON_STA 0xAA
extern void W25Q64_ReadData(uint32_t,uint32_t,uint8_t *);
extern void LCD_Address_Set(uint16_t,uint16_t,uint16_t,uint16_t);
extern ErrorStatus SPI2_DMA_Transfer(const uint8_t *,uint32_t);
extern uint8_t TouchKey_ReadData(uint8_t,uint8_t,uint8_t *);
#endif

#if UI_SCREEN_W != 240 || UI_SCREEN_H != 240 || LCD_W != 240 || LCD_H != 240
#error SmartLock requires a 240x240 panel
#endif
#if UI_PACK_SUGGESTED_BASE >= 0x800000u || UI_PACK_BYTES > (0x800000u-UI_PACK_SUGGESTED_BASE) || (UI_PACK_SUGGESTED_BASE & 4095u)
#error Invalid W25Q64 partition
#endif

typedef struct { uint32_t page; uint16_t action; char key; } sl_map_t;
#include "ui_smartlock_map.inc"
#include "ui_sl_events.inc"

static ui_rt_t display;
static ui_actions_t flow;
static ui_pack_t pack;
static ui_sl_hooks_t hooks;
static uint8_t ready,armed,stable;
static uint16_t previous;
static unsigned idle,away;

static int read_pack(void *ctx,uint32_t off,uint8_t *dst,uint32_t n) {
    (void)ctx;
    if(!dst || off>UI_PACK_BYTES || n>UI_PACK_BYTES-off)return -1;
    W25Q64_ReadData(UI_PACK_SUGGESTED_BASE+off,n,dst);
    return 0;
}

static int send_row(void *ctx,uint16_t x,uint16_t y,uint16_t w,const uint8_t *pixels) {
    ErrorStatus rc;
    (void)ctx;
    if(!pixels || !w || x+w>LCD_W || y>=LCD_H)return UI_BAD;
    LCD_Address_Set(x,y,(uint16_t)(x+w-1u),y);
    LCD_DC_DATA;
    LCD_CS_L;
    /* The SmartLock driver waits for DMA completion, TXE and BSY before return. */
    rc=SPI2_DMA_Transfer(pixels,2u*w);
    LCD_CS_H;
    return rc==SUCCESS ? UI_OK : UI_IO;
}

static void reset_entry(void) {
    if(hooks.edit)hooks.edit(hooks.ctx,UI_ACT_CLEAR);
    idle=0;
}

int ui_sl_init(const ui_sl_hooks_t *config) {
    int rc;
    ready=armed=stable=0;
    away=previous=0;
    hooks=config ? *config : (ui_sl_hooks_t){0};
    reset_entry();
    rc=ui_pack_open(&pack,read_pack,NULL,UI_PACK_BYTES);
    if(rc)return rc;
    if(pack.size!=UI_PACK_BYTES || pack.crc!=SL_EXPECTED_CRC || pack.version!=2)return UI_BAD;
    rc=ui_pack_verify(&pack,display.row,sizeof display.row);
    if(rc)return rc;
    rc=ui_actions_init(&flow,&display,&pack,send_row,NULL);
    if(!rc)ready=1;
    return rc;
}
uint32_t ui_sl_page(void) { return ready ? flow.page : 0; }
int ui_sl_flush(unsigned rows) { return ready ? ui_rt_flush(&display,rows) : UI_BAD; }
int ui_sl_time(unsigned hour,unsigned minute) {
    return ready ? ui_rt_time(&display,hour,minute) : UI_BAD;
}
int ui_sl_battery(unsigned percent) {
    return ready ? ui_rt_battery(&display,percent) : UI_BAD;
}
int ui_sl_event(unsigned event) {
    uint32_t target;
    int rc;
    if(!ready)return UI_BAD;
    target=sl_event_target(event);
    if(!target)return UI_NOT_FOUND;
    rc=ui_rt_show(&display,target);
    if(rc)return rc;
    away=0;
    flow.page=target;
    flow.entered=0;
    armed=stable=0;
    reset_entry();
    return UI_OK;
}

int ui_sl_home(void) {
    if(!ready)return UI_BAD;
    away=armed=stable=0;
    reset_entry();
    return ui_actions_nav(&flow,UI_KEY_HOME);
}

static const sl_map_t *lookup(char key) {
    const sl_map_t *m;
    for(m=sl_map;m->page;m++)if(m->page==flow.page && m->key==key)return m;
    return NULL;
}

static void cancel_input(void) {
    const sl_map_t *m=lookup(0);
    if(m)(void)ui_actions_key(&flow,m->action,UI_ACT_CLEAR,NULL,NULL);
    reset_entry();
}

static int press(char key) {
    const sl_map_t *m=lookup(0);
    int rc;
    unsigned event;
    if(!m) {
        m=lookup(key);
        if(!m)return UI_NOT_FOUND;
        return ui_actions_key(&flow,m->action,UI_ACT_PRESS,NULL,NULL);
    }
    event=key=='#'?UI_ACT_OK:key=='*'?UI_ACT_DEL:(unsigned)(key-'0');
    if(event==UI_ACT_DEL && !flow.entered)return UI_OK;
    rc=ui_actions_key(&flow,m->action,event,hooks.edit?hooks.verify:NULL,hooks.ctx);
    if(event==UI_ACT_OK) {
        if(rc!=UI_ACT_INCOMPLETE)reset_entry();
    } else if(rc==UI_OK) {
        if(hooks.edit)hooks.edit(hooks.ctx,event);
        idle=0;
    }
    return rc;
}

/* Poll every 10 ms. A second stable sample confirms both press and release. */
int ui_sl_sample(void) {
    static const char keys[]="7*41250836#9";
    uint8_t bytes[2];
    uint16_t mask;
    unsigned bit=0;
    if(!ready)return UI_BAD;
#if SL_HOME_SAMPLES > 0
    if(flow.page!=ui_scenes[0].id && ++away>=SL_HOME_SAMPLES)return ui_sl_home();
#endif
    if(flow.entered && ++idle>=1500u)cancel_input();
    if(TouchKey_ReadData(BUTTON_STA,2,bytes)) {
        armed=stable=0;
        cancel_input();
        return UI_IO;
    }
    mask=(uint16_t)(bytes[0]|((uint16_t)bytes[1]<<8));
    if(mask>=0x1000u || (mask && (mask&(mask-1u)))) {
        armed=stable=0;
        cancel_input();
        return UI_BAD;
    }
    if(!stable || mask!=previous) {
        if(stable && previous && mask)armed=0;
        previous=mask;
        stable=1;
        return UI_OK;
    }
    if(!mask) { armed=1; return UI_OK; }
    if(!armed)return UI_OK;
    armed=0;
    while((mask>>bit)!=1u)bit++;
    if(lookup(0) || lookup(keys[bit]))away=0;
    return press(keys[bit]);
}
