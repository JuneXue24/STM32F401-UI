/* STM32F401 integration example. Run in a single task while application
 * rendering and all other users of this dedicated Flash partition are paused.
 * Adapt callbacks to your BSP. No STM32 library assumptions. */
#include "link_receiver.h"
#include "ui_assets.h"

extern int board_update_mode_active(void); /* physical/local opt-in, 1 = enabled */
extern int board_flash_read(uint32_t address,uint8_t *out,uint32_t n);
extern int board_flash_erase_sector_wait(uint32_t address);
extern int board_flash_program_page_wait(uint32_t address,const uint8_t *src,uint32_t n);
extern int board_usart1_send_copy(const uint8_t *data,uint32_t n);

static dl_receiver_t receiver;
static int read_bytes(void *ctx,uint32_t a,uint8_t *p,uint32_t n) {
    (void)ctx;return board_flash_read(a,p,n);
}
static int erase_sector(void *ctx,uint32_t a) {
    (void)ctx;return board_flash_erase_sector_wait(a);
}
static int write_page(void *ctx,uint32_t a,const uint8_t *p,uint32_t n) {
    (void)ctx;return board_flash_program_page_wait(a,p,n);
}
static int armed(void *ctx) {
    (void)ctx;return board_update_mode_active()==1;
}
/* Call only after checking the W25Q64 and reserving a dedicated 4K-aligned
 * partition. Pass its actual size, not the entire chip size. */
int link_init(uint32_t reserved_bytes) {
    const dl_flash_t io={0,read_bytes,erase_sector,write_page,armed};
    if(UI_PACK_BYTES>reserved_bytes)return -1;
    return dl_receiver_init(&receiver,&io,UI_PACK_SUGGESTED_BASE,reserved_bytes);
}
/* Supply each received byte once. UART IDLE/DMA chunks need not match packets. */
int link_process(const uint8_t *data,uint32_t n) {
    uint32_t i;
    for(i=0;i<n;i++) {
        unsigned count=dl_receive(&receiver,data[i]);
        if(count && board_usart1_send_copy(receiver.reply,count))return -1;
    }
    return 0;
}
