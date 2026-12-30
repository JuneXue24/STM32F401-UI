#include "ui_pack.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>
static int read_file(void *ctx,uint32_t off,uint8_t *dst,uint32_t n) {
    FILE *f=ctx;
    return fseek(f,(long)off,SEEK_SET) || fread(dst,1,n,f)!=n ? -1:0;
}
int main(int argc,char **argv) {
    ui_pack_t p;
    ui_entry_t e;
    uint8_t row[480];
    uint8_t mask[]={0,128,255};
    uint8_t expected[]={0,0,0x84,0x10,0xff,0xff};
    FILE *f;
    unsigned i,y;
    assert(argc==2);
    f=fopen(argv[1],"rb");
    assert(f && ui_pack_open(&p,read_file,f,230496)==UI_OK);
    assert(p.count==2 && ui_pack_verify(&p,row,sizeof row)==UI_OK);
    assert(ui_pack_find(&p,0x3000001,&e)==UI_NOT_FOUND);
    for(i=0;i<2;i++) {
        unsigned lit=0;
        assert(ui_pack_find(&p,0x3000000u+2*i,&e)==UI_OK);
        assert(e.format==UI_RGB565 && e.width==240 && e.height==240);
        for(y=0;y<240;y++) {
            unsigned x;
            assert(ui_pack_read_row(&p,&e,(uint16_t)y,row,sizeof row)==UI_OK);
            assert(row[0]==(i?0:0x10) && row[1]==(i?0:0xc5));
            for(x=0;x<480;x+=2) if(row[x]==255 && row[x+1]==255) lit++;
        }
        assert(lit>0);
    }
    fclose(f);
    assert(UI_FACE_GLYPH_ID(1,0x9501)==0x40209501u);
    assert(ui_a8_row(mask,3,0xffff,0,row,5)==UI_BAD);
    assert(ui_a8_row(mask,3,0xffff,0,row,6)==UI_OK);
    assert(!memcmp(row,expected,6));
    assert(ui_a8_row(mask,3,0xf800,0x001f,row,6)==UI_OK);
    assert(row[0]==0 && row[1]==31 && row[4]==248 && row[5]==0);
    puts("Two pages, 480 rows, sparse ID lookup and A8 blending passed");
    return 0;
}
