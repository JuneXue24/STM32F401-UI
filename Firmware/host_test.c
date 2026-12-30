#include "ui_pack.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
static int rd(void *ctx,uint32_t off,uint8_t *dst,uint32_t len){FILE *f=ctx;return fseek(f,(long)off,SEEK_SET)||fread(dst,1,len,f)!=len?-1:0;}
int main(int argc,char **argv){ui_pack_t p;ui_entry_t e;uint8_t scratch[512];FILE *f;assert(argc==2);f=fopen(argv[1],"rb");assert(f);assert(ui_pack_open(&p,rd,f,6u*1024u*1024u)==0);assert(p.count==577);assert(ui_pack_verify(&p,scratch,sizeof scratch)==0);assert(ui_pack_find(&p,0x30000,&e)==0);assert(e.width==240&&e.height==240&&e.format==UI_RGB565);assert(ui_pack_read_row(&p,&e,239,scratch,sizeof scratch)==0);assert(ui_pack_read_row(&p,&e,240,scratch,sizeof scratch)==UI_BAD);assert(ui_pack_find(&p,UI_GLYPH_ID(0x5BC6),&e)==0&&e.width==24&&e.format==UI_MONO1);assert(ui_pack_find(&p,0xFFFFFFFF,&e)==UI_NOT_FOUND);assert(ui_pack_open(&p,rd,f,32)==UI_BAD);fclose(f);puts("C99 reader: all checks passed");return 0;}
