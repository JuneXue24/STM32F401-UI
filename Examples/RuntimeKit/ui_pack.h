#ifndef UI_PACK_H
#define UI_PACK_H
#include <stdint.h>
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif
/* Return 0 on success; address is relative to pack base, not physical flash. */
typedef int (*ui_read_fn)(void *ctx,uint32_t offset,uint8_t *dst,uint32_t len);
typedef struct { ui_read_fn read; void *ctx; uint32_t count, size, data_offset, capacity, crc, version; } ui_pack_t;
typedef struct { uint32_t id,offset,length,crc; uint16_t width,height,stride,advance,duration; uint8_t kind,format,codec; uint32_t shared; } ui_entry_t;
enum { UI_MONO1=1,UI_A8=2,UI_RGB565=3 };
enum { UI_RAW=0, UI_RLE=1, UI_IDX4=2, UI_IDX8=3, UI_ALPHA2=4, UI_ALPHA4=5 };
enum { UI_OK=0,UI_IO=-1,UI_BAD=-2,UI_NOT_FOUND=-3 };
int ui_pack_open(ui_pack_t *p,ui_read_fn read,void *ctx,uint32_t capacity);
int ui_pack_find(const ui_pack_t *p,uint32_t id,ui_entry_t *e);
int ui_pack_verify(const ui_pack_t *p,uint8_t *scratch,uint32_t scratch_len);
int ui_pack_read_row(const ui_pack_t *p,const ui_entry_t *e,uint16_t y,uint8_t *dst,uint32_t capacity);
/* slot must be 0..511, cp must be a valid Unicode scalar. */
#define UI_FACE_GLYPH_ID(slot,cp) (0x40000000u | ((uint32_t)(slot)<<21) | (uint32_t)(cp))
/* Foreground/background use host-order RGB565; output is MSB first. */
int ui_a8_row(const uint8_t *mask,uint16_t width,uint16_t fg,uint16_t bg,
              uint8_t *out,uint32_t capacity);
/* Unicode scalar lookup for built-in Chinese / custom glyphs (ASCII uses direct ID). */
#define UI_GLYPH_ID(cp) ((uint32_t)(cp)<127u ? (uint32_t)(cp) : (0x20000000u+(uint32_t)(cp)))
#ifdef __cplusplus
}
#endif
#endif
