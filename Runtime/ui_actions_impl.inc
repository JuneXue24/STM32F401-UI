/* Included once by generated ui_actions.c. No heap, frame buffer or stored digits. */
static int valid(const ui_actions_t *a) {
    return a && a->ui && a->lcd && a->ui->ctx==a && a->ui->scenes==ui_scenes &&
           a->ui->current<UI_SCENE_COUNT && ui_scenes[a->ui->current].id==a->page;
}

static void refresh_pin(ui_actions_t *a) {
    const pin_t *p;
    ui_rt_t *u=a->ui;
    for(p=pins;p->page;p++) {
        unsigned x,y,right,bottom;
        if(p->page!=a->page)continue;
        x=p->x<0?0u:(unsigned)p->x;
        y=p->y<0?0u:(unsigned)p->y;
        right=(unsigned)(p->x+p->w);
        bottom=(unsigned)(p->y+p->h);
        if(right>UI_SCREEN_W)right=UI_SCREEN_W;
        if(bottom>UI_SCREEN_H)bottom=UI_SCREEN_H;
        if(u->y==u->bottom) {
            u->x=(uint16_t)x; u->y=(uint16_t)y;
            u->right=(uint16_t)right; u->bottom=(uint16_t)bottom;
        } else {
            if(x<u->x)u->x=(uint16_t)x;
            if(y<u->y)u->y=(uint16_t)y;
            if(right>u->right)u->right=(uint16_t)right;
            if(bottom>u->bottom)u->bottom=(uint16_t)bottom;
        }
    }
}

/* ui_rt_flush supplies a slice of its own writable RGB565 row. */
static int overlay(void *context,uint16_t x,uint16_t y,uint16_t w,const uint8_t *src) {
    ui_actions_t *a=context;
    const pin_t *p;
    if(!valid(a)||x+w>UI_SCREEN_W||src!=a->ui->row+2*x)return UI_BAD;
    for(p=pins;a->entered && p->page;p++) {
        int dx,dy,i;
        if(p->page!=a->page||y<p->y||y>=p->y+p->h)continue;
        dy=((int)y-p->y)*20/p->h-10;
        for(i=x;i<x+w;i++) {
            int sx;
            if(i<p->x||i>=p->x+p->w)continue;
            sx=(i-p->x)*144/p->w;
            dx=sx%24-12;
            if(sx/24<a->entered && dx*dx+dy*dy<=36) {
                a->ui->row[2*i]=(uint8_t)(p->color>>8);
                a->ui->row[2*i+1]=(uint8_t)p->color;
            }
        }
    }
    return a->lcd(a->lcd_ctx,x,y,w,src);
}

int ui_actions_init(ui_actions_t *a,ui_rt_t *ui,const ui_pack_t *pack,ui_lcd_fn lcd,void *ctx) {
    int rc;
    if(!a||!ui||!pack||!lcd)return UI_BAD;
    a->ui=ui; a->lcd=lcd; a->lcd_ctx=ctx; a->entered=0; a->page=ui_scenes[0].id;
    rc=ui_rt_init(ui,pack,ui_scenes,UI_SCENE_COUNT,overlay,a);
    if(rc)a->ui=NULL;
    return rc;
}

int ui_actions_nav(ui_actions_t *a,int key) {
    int rc;
    if(!valid(a))return UI_BAD;
    rc=ui_rt_key(a->ui,key);
    if(!rc) {
        if(a->entered && a->page==ui_scenes[a->ui->current].id)refresh_pin(a);
        a->entered=0;
        a->page=ui_scenes[a->ui->current].id;
    }
    return rc;
}

int ui_actions_key(ui_actions_t *a,unsigned action,unsigned key,ui_verify_fn verify,void *ctx) {
    const action_t *b;
    int rc;
    if(!valid(a))return UI_BAD;
    for(b=actions;b->page;b++)if(b->page==a->page && b->action==action)break;
    if(!b->page)return UI_NOT_FOUND;
    if(b->keypad) {
        if(key<=9u) {
            if(a->entered>=6)return UI_ACT_LIMIT;
            a->entered++;
        } else if(key==UI_ACT_DEL) {
            if(a->entered)a->entered--;
        } else if(key==UI_ACT_CLEAR) {
            a->entered=0;
        } else if(key==UI_ACT_OK) {
            if(a->entered!=6)return UI_ACT_INCOMPLETE;
            a->entered=0;
            refresh_pin(a);
            if(!b->target)return UI_NOT_FOUND;
            if(!verify||verify(ctx,a->page,action)!=1)return UI_ACT_DENIED;
        } else return UI_BAD;
        if(key!=UI_ACT_OK) { refresh_pin(a); return UI_OK; }
    } else if(key!=UI_ACT_PRESS)return UI_BAD;
    if(!b->target)return UI_NOT_FOUND;
    rc=ui_rt_show(a->ui,b->target);
    if(!rc) { a->page=b->target; a->entered=0; }
    return rc;
}
