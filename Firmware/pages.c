/* Host-side generator. Only numeric constants enter generated C files. */
#include "include/UICompiler.h"
#include <stdio.h>
int uif_pages(const uint32_t *values,uint32_t count,char *out,uint32_t cap,int header) {
    uint32_t i,j,n=0;
    if(!values||!count||count>32||!out||!cap)return -1;
#define EMIT(...) do {int written=snprintf(out+n,cap-n,__VA_ARGS__); \
    if(written<0||(uint32_t)written>=cap-n)return -1; \
    n+=(uint32_t)written;} while(0)
    if(header) {
        EMIT("#ifndef UI_PAGES_H\n#define UI_PAGES_H\n#include \"ui_runtime.h\"\n");
        EMIT("#define UI_SCENE_COUNT %uu\n",(unsigned)count);
        for(i=0;i<count;i++)EMIT("#define UI_SCENE_%08X 0x%08Xu\n",(unsigned)values[i*21],(unsigned)values[i*21]);
        EMIT("extern const ui_scene_t ui_scenes[UI_SCENE_COUNT];\n#endif\n");
    } else {
        EMIT("#include \"ui_pages.h\"\nconst ui_scene_t ui_scenes[UI_SCENE_COUNT] = {\n");
        for(i=0;i<count;i++) {
            EMIT("    {0x%08Xu, {",(unsigned)values[i*21]);
            for(j=0;j<4;j++) {
                const uint32_t *v=values+i*21+1+j*5;
                if(v[0]>320||v[1]>320||v[2]>320-v[0]||v[3]>320-v[1]||v[4]>65535)return -1;
                EMIT("{%u,%u,%u,%u,0x%04X}%s",(unsigned)v[0],(unsigned)v[1],
                     (unsigned)v[2],(unsigned)v[3],(unsigned)v[4],j==3?"":",");
            }
            EMIT("}},\n");
        }
        EMIT("};\n");
    }
    return (int)n;
#undef EMIT
}
