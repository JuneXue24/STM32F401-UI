#ifndef UI_PLAYER_H
#define UI_PLAYER_H
#include "ui_pack.h"
#ifdef __cplusplus
extern "C" {
#endif
#define UI_ANIM_BASE 0x05000000u
enum { UI_PLAY_DONE=1, UI_PLAY_BUSY=2 };
/* Return UI_OK after consuming or copying bytes. Return UI_PLAY_BUSY before
   accepting any bytes if the LCD queue is full. Negative means I/O failure. */
typedef int (*ui_submit_fn)(void *,uint16_t x,uint16_t y,uint16_t w,const uint8_t *rgb);
typedef struct {
    const ui_pack_t *pack;
    ui_submit_fn submit;
    void *ctx;
    ui_entry_t frame;
    uint32_t index,due;
    uint16_t row;
    uint8_t loop,phase;
    uint8_t pixels[480];
} ui_player_t;
int ui_player_start(ui_player_t *,const ui_pack_t *,ui_submit_fn,void *,int loop);
int ui_player_tick(ui_player_t *,uint32_t now_ms,uint16_t max_rows);
#ifdef __cplusplus
}
#endif
#endif
