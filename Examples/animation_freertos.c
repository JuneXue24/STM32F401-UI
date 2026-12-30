/* Example: one task, one SPI Flash reader and one ordered LCD queue.
 * Link with ui_pack.c + ui_player.c. Replace the four board adapters. */
#include "FreeRTOS.h"
#include "task.h"
#include "ui_player.h"
#include "ui_assets.h"

extern int board_flash_read(uint32_t address,uint8_t *out,uint32_t bytes);
extern uint32_t board_monotonic_ms(void);
extern int board_lcd_try_copy(uint16_t x,uint16_t y,uint16_t width,const uint8_t *data);
extern void board_movie_result(int status);

static ui_pack_t pack;
static ui_player_t player;
static int read_at(void *ctx,uint32_t offset,uint8_t *data,uint32_t len) {
    (void)ctx;
    return board_flash_read(UI_PACK_SUGGESTED_BASE+offset,data,len);
}
static int submit(void *ctx,uint16_t x,uint16_t y,uint16_t width,const uint8_t *row) {
    (void)ctx;
    /* Return UI_PLAY_BUSY before accepting data if the queue is full.
     * On UI_OK the queue owns its COPY, not the caller's row pointer. */
    return board_lcd_try_copy(x,y,width,row);
}
void AnimationTask(void *arg) {
    int rc;
    (void)arg;
    rc=ui_pack_open(&pack,read_at,NULL,UI_PACK_BYTES);
    if(rc==UI_OK) rc=ui_pack_verify(&pack,player.pixels,sizeof player.pixels);
    if(rc==UI_OK) rc=ui_player_start(&player,&pack,submit,NULL,0);
    while(rc==UI_OK || rc==UI_PLAY_BUSY) {
        rc=ui_player_tick(&player,board_monotonic_ms(),8);
        if(rc==UI_OK || rc==UI_PLAY_BUSY) vTaskDelay(1);
    }
    board_movie_result(rc);
    vTaskDelete(NULL);
}
