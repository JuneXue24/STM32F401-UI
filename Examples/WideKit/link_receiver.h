#ifndef UIF_LINK_RECEIVER_H
#define UIF_LINK_RECEIVER_H
#include "link_wire.h"
typedef struct {
    void *ctx;
    int (*read)(void *,uint32_t,uint8_t *,uint32_t);
    int (*erase4k)(void *,uint32_t);
    int (*program)(void *,uint32_t,const uint8_t *,uint32_t);
    int (*enabled)(void *); /* nonzero only while local update mode is armed */
} dl_flash_t;
typedef struct {
    dl_flash_t io;
    dl_parser_t parser;
    uint32_t base,span,token,sequence,total,request_crc,cursor,sector_end;
    uint8_t reply[DL_MAX],scratch[256],writing,active;
    unsigned reply_size;
} dl_receiver_t;
int dl_receiver_init(dl_receiver_t *,const dl_flash_t *,uint32_t base,uint32_t span);
/* Call from a single task. Send reply[0..return_value) before feeding another byte. */
unsigned dl_receive(dl_receiver_t *,uint8_t byte);
#endif
