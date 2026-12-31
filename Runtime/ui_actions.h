#ifndef UI_ACTIONS_H
#define UI_ACTIONS_H
#include "ui_pages.h"
#ifdef __cplusplus
extern "C" {
#endif

/* The board owns credential input and verification. No digits are retained here. */
enum { UI_ACT_PRESS=10, UI_ACT_DEL=11, UI_ACT_OK=12, UI_ACT_CLEAR=13 };
enum { UI_ACT_INCOMPLETE=-10, UI_ACT_DENIED=-11, UI_ACT_LIMIT=-12 };
typedef int (*ui_verify_fn)(void *ctx, uint32_t page, unsigned action);
typedef struct {
    ui_rt_t *ui;
    ui_lcd_fn lcd;
    void *lcd_ctx;
    uint32_t page;
    uint8_t entered;
} ui_actions_t;

int ui_actions_init(ui_actions_t *a,ui_rt_t *ui,const ui_pack_t *pack,ui_lcd_fn lcd,void *ctx);
int ui_actions_key(ui_actions_t *a,unsigned action,unsigned key,ui_verify_fn verify,void *ctx);
int ui_actions_nav(ui_actions_t *a,int key);
#ifdef __cplusplus
}
#endif
#endif
