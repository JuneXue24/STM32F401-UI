#include "ui_pack.h"
#include <assert.h>
#include <stdio.h>

static int rd(void *ctx, uint32_t off, uint8_t *dst, uint32_t len) {
    FILE *f = ctx;
    return fseek(f, (long)off, SEEK_SET) || fread(dst,1,len,f) != len ? -1 : 0;
}
int main(int argc, char **argv) {
    uint8_t buf[480];
    ui_pack_t p;
    ui_entry_t e;
    FILE *f;
    unsigned y;
    assert(argc == 2);
    f = fopen(argv[1],"rb");
    assert(f);
    assert(ui_pack_open(&p,rd,f,115264) == UI_OK);
    assert(p.count == 1 && ui_pack_verify(&p,buf,sizeof buf) == UI_OK);
    assert(ui_pack_find(&p,0x03000000u,&e) == UI_OK);
    assert(e.format == UI_RGB565 && e.width == 240 && e.height == 240 && e.stride == 480);
    for (y=0; y<240; ++y) {
        assert(ui_pack_read_row(&p,&e,(uint16_t)y,buf,sizeof buf) == UI_OK);
        assert(buf[0] == 0x10 && buf[1] == 0xC5);
        if (y == 220) assert(buf[240] == 0x5B && buf[241] == 0x2E);
    }
    assert(ui_pack_read_row(&p,&e,0,buf,479) == UI_BAD);
    assert(ui_pack_read_row(&p,&e,240,buf,480) == UI_BAD);
    fclose(f);
    puts("UIF1 single page: CRC, 240 rows, RGB565 and bounds passed");
    return 0;
}
