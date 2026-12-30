#ifndef UI_RUNTIME_H
#define UI_RUNTIME_H
#include "ui_pack.h"
#include "ui_display.h"
#if UI_SCREEN_W < 1 || UI_SCREEN_W > 320 || UI_SCREEN_H < 1 || UI_SCREEN_H > 320
#error Invalid_display_size
#endif
#ifdef __cplusplus
extern "C" {
#endif
#define UI_FONT_DEFAULT 0xffffu
#define UI_TEXT_MAX 16
enum { UI_CLOCK, UI_BATTERY, UI_PIN, UI_LABEL, UI_FIELD_COUNT };
enum { UI_KEY_NEXT=1, UI_KEY_PREVIOUS=2, UI_KEY_HOME=3 };
enum { UI_IDLE=0, UI_PENDING=1, UI_QUEUE_FULL=2 };
typedef struct { uint16_t x,y,w,h; uint16_t rgb; } ui_box_t;
typedef struct { uint32_t id; ui_box_t box[UI_FIELD_COUNT]; } ui_scene_t;
/* UI_OK: copied. UI_QUEUE_FULL: nothing accepted. Other: fail. */
typedef int (*ui_lcd_fn)(void *,uint16_t,uint16_t,uint16_t,const uint8_t *);
typedef struct {
    ui_entry_t glyph[UI_TEXT_MAX];
    uint8_t count;
} ui_run_t;
typedef struct {
    const ui_pack_t *pack;
    const ui_scene_t *scenes;
    ui_lcd_fn lcd;
    void *ctx;
    uint16_t count,current;
    ui_entry_t background;
    ui_run_t run[UI_FIELD_COUNT];
    uint16_t x,y,right,bottom;
    uint8_t row[2*UI_SCREEN_W],mask[UI_SCREEN_W];
} ui_rt_t;
int ui_rt_init(ui_rt_t *,const ui_pack_t *,const ui_scene_t *,uint16_t,ui_lcd_fn,void *);
int ui_rt_show(ui_rt_t *,uint32_t id);
int ui_rt_key(ui_rt_t *,int key);
int ui_rt_time(ui_rt_t *,unsigned hour,unsigned minute);
int ui_rt_battery(ui_rt_t *,unsigned percent);
int ui_rt_pin(ui_rt_t *,unsigned length);
int ui_rt_label(ui_rt_t *,const char *utf8,uint16_t font_slot);
int ui_rt_flush(ui_rt_t *,unsigned row_budget);
#ifdef __cplusplus
}
#endif
#endif
