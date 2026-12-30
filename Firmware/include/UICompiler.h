#ifndef UI_COMPILER_H
#define UI_COMPILER_H
#include <stdint.h>
/* Separate source and destination buffers. Host only. Returns 0 on failure. */
uint32_t uif_compile(const uint8_t *src,uint32_t size,uint8_t *dst,uint32_t capacity);
int uif_validate(const uint8_t *data,uint32_t size);
/* RGB565, 240 x 240, MSB first. Returns x | y<<8 | (w-1)<<16 | (h-1)<<24 or 0xffff for hold. */
uint32_t uif_dirty(const uint8_t *prev,const uint8_t *next);
int uif_pages(const uint32_t *values,uint32_t count,char *out,uint32_t cap,int header);
typedef int (*dl_progress_fn)(void *,uint32_t,uint32_t,uint32_t,uint32_t);
int dl_serial(const char *path,int baud,int mode,const uint8_t *data,uint32_t size,uint32_t *base,uint32_t *span,dl_progress_fn progress,void *context);
#endif
