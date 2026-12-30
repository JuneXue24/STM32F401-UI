/* Integration sketch. Implement these two hardware adapters with your actual drivers.
 * No hardcoded W25Q64 / ST7789 function signatures, no flash writes. */
#include "ui_pack.h"
#include "ui_assets.h"
extern int board_flash_read(uint32_t physical_addr, uint8_t *buf, uint32_t len);
extern int board_lcd_write_rgb565_row(uint16_t x,uint16_t y,uint16_t width,const uint8_t *big_endian_data);
static ui_pack_t pack;
static uint8_t row[480]; /* 240 pixels; protect with mutex when called by multiple tasks */
static int flash_read(void *ctx,uint32_t offset,uint8_t *dst,uint32_t len){(void)ctx;return board_flash_read(UI_PACK_SUGGESTED_BASE+offset,dst,len);}
int app_ui_init(void){int rc=ui_pack_open(&pack,flash_read,0,0x800000u-UI_PACK_SUGGESTED_BASE);if(rc)return rc;return ui_pack_verify(&pack,row,sizeof(row));}
int app_ui_draw_rgb(uint32_t id,uint16_t x,uint16_t y){ui_entry_t e;uint16_t i;int rc=ui_pack_find(&pack,id,&e);if(rc)return rc;if(e.format!=UI_RGB565||e.stride>sizeof(row)||x>=240||y>=240||e.width>240-x||e.height>240-y)return UI_BAD;for(i=0;i<e.height;i++){rc=ui_pack_read_row(&pack,&e,i,row,sizeof(row));if(rc)return rc;if(board_lcd_write_rgb565_row(x,y+i,e.width,row)!=0)return UI_IO;}return UI_OK;}
