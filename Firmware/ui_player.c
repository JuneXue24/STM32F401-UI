#include "ui_player.h"
#include <string.h>
enum { LOAD, DRAW, HOLD, FINISHED, RETRY };
static int load_frame(ui_player_t *a) {
    ui_entry_t *f=&a->frame;
    int rc=ui_pack_find(a->pack,UI_ANIM_BASE+a->index,f);
    if(rc)return rc;
    if(f->format!=UI_RGB565 || f->kind!=5 || !f->duration)return UI_BAD;
    if(!a->index && (f->advance || f->width!=240 || f->height!=240))return UI_BAD;
    if(f->advance==0xffffu) {
        if(f->width!=1 || f->height!=1)return UI_BAD;
    } else if((f->advance&255u)+f->width>240u || (f->advance>>8)+f->height>240u)return UI_BAD;
    a->row=0;
    a->phase=DRAW;
    return UI_OK;
}
int ui_player_start(ui_player_t *a,const ui_pack_t *p,ui_submit_fn submit,void *ctx,int loop) {
    if(!a||!p||!p->read||!submit||!p->count||p->count>240||p->version!=2)return UI_BAD;
    memset(a,0,sizeof *a);
    a->pack=p;a->submit=submit;a->ctx=ctx;a->loop=(uint8_t)(loop!=0);
    return load_frame(a);
}
int ui_player_tick(ui_player_t *a,uint32_t now,uint16_t budget) {
    int rc;
    ui_entry_t *f;
    if(!a||!a->pack||!a->submit||!budget)return UI_BAD;
    if(a->phase==FINISHED)return UI_PLAY_DONE;
    if(a->phase==HOLD) {
        if(now-a->due>=0x80000000u)return UI_OK;
        if(++a->index==a->pack->count) {
            if(!a->loop){a->phase=FINISHED;return UI_PLAY_DONE;}
            a->index=0;
        }
        a->phase=LOAD;
    }
    if(a->phase==LOAD){rc=load_frame(a);if(rc)return rc;}
    f=&a->frame;
    if(f->advance!=0xffffu) {
        while(budget-- && a->row<f->height) {
            if(a->phase!=RETRY) {
                rc=ui_pack_read_row(a->pack,f,a->row,a->pixels,sizeof a->pixels);
                if(rc)return rc;
            }
            rc=a->submit(a->ctx,f->advance&255u,(f->advance>>8)+a->row,f->width,a->pixels);
            if(rc==UI_PLAY_BUSY){a->phase=RETRY;return rc;}
            if(rc)return UI_IO;
            a->phase=DRAW;
            ++a->row;
        }
        if(a->row<f->height)return UI_OK;
    }
    a->phase=HOLD;
    a->due=now+f->duration;
    return UI_OK;
}
