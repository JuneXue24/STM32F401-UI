#include "include/UICompiler.h"
#include <stdio.h>
#include <stdlib.h>
int main(int argc,char **argv) {
    if(argc!=3){fprintf(stderr,"usage: compact input_UIF1.bin output_UIF2.bin\n");return 2;}
    FILE *f=fopen(argv[1],"rb");
    if(!f||fseek(f,0,SEEK_END))return 1;
    long len=ftell(f);
    if(len<32||len>256*1024*1024)return 1;
    rewind(f);
    uint8_t *src=malloc(len),*dst=malloc(len);
    if(!src||!dst||fread(src,1,len,f)!=(size_t)len)return 1;
    fclose(f);
    uint32_t n=uif_compile(src,(uint32_t)len,dst,(uint32_t)len);
    if(!n){fprintf(stderr,"invalid input or roundtrip failure\n");return 1;}
    f=fopen(argv[2],"wb");
    if(!f||fwrite(dst,1,n,f)!=n||fclose(f))return 1;
    printf("%ld -> %u bytes, saved %.2f%%, all rows identical\n",len,n,100.0*(len-n)/len);
    free(src);free(dst);
    return 0;
}
