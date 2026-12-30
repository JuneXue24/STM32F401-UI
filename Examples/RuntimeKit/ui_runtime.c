#include "ui_runtime.h"
#include <string.h>

static int ready(const ui_rt_t *u) {
    return u && u->pack && u->scenes && u->lcd && u->current<u->count;
}
int ui_rt_show(ui_rt_t *u,uint32_t id) {
    ui_entry_t bg;
    uint16_t i;
    int rc;
    if(!u||!u->pack||!u->scenes||!u->lcd)return UI_BAD;
    for(i=0;i<u->count && u->scenes[i].id!=id;i++){}
    if(i==u->count)return UI_NOT_FOUND;
    rc=ui_pack_find(u->pack,id,&bg);
    if(rc)return rc;
    if(bg.kind!=4 || bg.format!=UI_RGB565 || bg.width!=UI_SCREEN_W || bg.height!=UI_SCREEN_H)return UI_BAD;
    u->current=i;u->background=bg;
    memset(u->run,0,sizeof u->run);
    u->x=u->y=0;u->right=UI_SCREEN_W;u->bottom=UI_SCREEN_H;
    return UI_OK;
}
int ui_rt_init(ui_rt_t *u,const ui_pack_t *p,const ui_scene_t *s,uint16_t n,ui_lcd_fn lcd,void *ctx) {
    unsigned i,j;
    if(!u||!p||!s||!n||n>32||!lcd)return UI_BAD;
    memset(u,0,sizeof *u);
    for(i=0;i<n;i++) {
        for(j=0;j<i;j++)if(s[j].id==s[i].id)return UI_BAD;
        for(j=0;j<UI_FIELD_COUNT;j++) {
            const ui_box_t *b=&s[i].box[j];
            if(b->x+b->w>UI_SCREEN_W||b->y+b->h>UI_SCREEN_H)return UI_BAD;
        }
    }
    u->pack=p;u->scenes=s;u->count=n;u->current=n;u->lcd=lcd;u->ctx=ctx;
    return ui_rt_show(u,s[0].id);
}
int ui_rt_key(ui_rt_t *u,int key) {
    unsigned i;
    if(!ready(u))return UI_BAD;
    i=u->current;
    switch(key) {
    case UI_KEY_NEXT:i=(i+1)%u->count;break;
    case UI_KEY_PREVIOUS:i=(i+u->count-1)%u->count;break;
    case UI_KEY_HOME:i=0;break;
    default:return UI_BAD;
    }
    return i==u->current?UI_OK:ui_rt_show(u,u->scenes[i].id);
}
static void dirty(ui_rt_t *u,const ui_box_t *b) {
    if(u->y==u->bottom) {
        u->x=b->x;u->y=b->y;u->right=b->x+b->w;u->bottom=b->y+b->h;
    } else {
        if(b->x<u->x)u->x=b->x;
        if(b->y<u->y)u->y=b->y;
        if(b->x+b->w>u->right)u->right=b->x+b->w;
        if(b->y+b->h>u->bottom)u->bottom=b->y+b->h;
    }
}
static int scalar(const unsigned char **s,uint32_t *out) {
    uint32_t c=*(*s)++,min;
    unsigned n,i;
    if(c<128){*out=c;return c>=32 && c!=127;}
    if(c>=194 && c<=223){n=1;c&=31;min=128;}
    else if(c>=224 && c<=239){n=2;c&=15;min=2048;}
    else if(c>=240 && c<=244){n=3;c&=7;min=65536;}
    else return 0;
    for(i=0;i<n;i++){
        unsigned b=**s;
        if((b&192)!=128)return 0;
        (*s)++;c=(c<<6)|(b&63);
    }
    *out=c;
    return c>=min && c<=0x10ffff && !(c>=0xd800 && c<=0xdfff);
}
static int text(ui_rt_t *u,unsigned field,const char *str,uint16_t slot) {
    const unsigned char *s=(const unsigned char *)str;
    ui_run_t next;
    const ui_box_t *b;
    unsigned n=0,pen=0,i;
    if(!ready(u)||!str||(slot!=UI_FONT_DEFAULT&&slot>=512))return UI_BAD;
    b=&u->scenes[u->current].box[field];
    if(!b->w||!b->h)return UI_NOT_FOUND;
    while(*s) {
        uint32_t cp,id;
        int rc;
        ui_entry_t *g;
        if(n==UI_TEXT_MAX||!scalar(&s,&cp))return UI_BAD;
        id=slot==UI_FONT_DEFAULT?UI_GLYPH_ID(cp):UI_FACE_GLYPH_ID(slot,cp);
        g=&next.glyph[n++];
        rc=ui_pack_find(u->pack,id,g);
        if(rc)return rc;
        if(g->kind!=1||(g->format!=UI_MONO1&&g->format!=UI_A8)||
           pen+g->width>b->w||g->height>b->h)return UI_BAD;
        pen+=g->advance?g->advance:g->width;
    }
    if(n==u->run[field].count) {
        for(i=0;i<n;i++)if(next.glyph[i].id!=u->run[field].glyph[i].id)break;
        if(i==n)return UI_OK;
    }
    memcpy(u->run[field].glyph,next.glyph,n*sizeof(ui_entry_t));
    u->run[field].count=(uint8_t)n;
    dirty(u,b);
    return UI_OK;
}
int ui_rt_label(ui_rt_t *u,const char *s,uint16_t slot){return text(u,UI_LABEL,s,slot);}
int ui_rt_pin(ui_rt_t *u,unsigned n) {
    char buf[13];
    if(n>12)return UI_BAD;
    memset(buf,'*',n);buf[n]=0;
    return text(u,UI_PIN,buf,UI_FONT_DEFAULT);
}
int ui_rt_time(ui_rt_t *u,unsigned h,unsigned m) {
    char b[6]="00:00";
    if(h>23||m>59)return UI_BAD;
    b[0]+=(char)(h/10);b[1]+=(char)(h%10);b[3]+=(char)(m/10);b[4]+=(char)(m%10);
    return text(u,UI_CLOCK,b,UI_FONT_DEFAULT);
}
int ui_rt_battery(ui_rt_t *u,unsigned v) {
    char b[5]="000%";
    if(v>100)return UI_BAD;
    b[0]+=(char)(v/100);b[1]+=(char)(v/10%10);b[2]+=(char)(v%10);
    return text(u,UI_BATTERY,b+(v>=100?0:v>=10?1:2),UI_FONT_DEFAULT);
}
static uint16_t mix(uint16_t fg,uint16_t bg,unsigned alpha) {
    unsigned inv=255-alpha;
    unsigned r=((fg>>11)*alpha+(bg>>11)*inv+127)/255;
    unsigned g=(((fg>>5)&63)*alpha+((bg>>5)&63)*inv+127)/255;
    unsigned b=((fg&31)*alpha+(bg&31)*inv+127)/255;
    return (uint16_t)((r<<11)|(g<<5)|b);
}
static int render(ui_rt_t *u) {
    unsigned i,j,k;
    int rc=ui_pack_read_row(u->pack,&u->background,u->y,u->row,sizeof u->row);
    if(rc)return rc;
    for(i=0;i<UI_FIELD_COUNT;i++) {
        const ui_box_t *b=&u->scenes[u->current].box[i];
        unsigned x=b->x;
        if(u->y<b->y||u->y>=b->y+b->h)continue;
        for(j=0;j<u->run[i].count;j++) {
            const ui_entry_t *g=&u->run[i].glyph[j];
            if(u->y-b->y<g->height) {
                rc=ui_pack_read_row(u->pack,g,(uint16_t)(u->y-b->y),u->mask,sizeof u->mask);
                if(rc)return rc;
                for(k=0;k<g->width;k++) {
                    uint8_t *d=u->row+2*(x+k);
                    unsigned a=g->format==UI_A8?u->mask[k]:(u->mask[k/8]&(128u>>(k%8))?255u:0u);
                    if(a) {
                        uint16_t c=mix(b->rgb,(uint16_t)(d[0]*256u+d[1]),a);
                        d[0]=(uint8_t)(c>>8);d[1]=(uint8_t)c;
                    }
                }
            }
            x+=g->advance?g->advance:g->width;
        }
    }
    return UI_OK;
}
int ui_rt_flush(ui_rt_t *u,unsigned budget) {
    int rc;
    if(!ready(u)||!budget)return UI_BAD;
    while(budget-- && u->y<u->bottom) {
        rc=render(u);if(rc)return rc;
        rc=u->lcd(u->ctx,u->x,u->y,(uint16_t)(u->right-u->x),u->row+2*u->x);
        if(rc==UI_QUEUE_FULL)return rc;
        if(rc)return UI_IO;
        u->y++;
    }
    return u->y==u->bottom?UI_IDLE:UI_PENDING;
}
