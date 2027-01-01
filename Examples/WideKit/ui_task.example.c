/* Optional FreeRTOS adapter. Create this queue and initialize ui once before
 * starting producers. Call ui_rt_* only from this task. */
#include "FreeRTOS.h"
#include "task.h"
#include "queue.h"
#include "ui_task.example.h"
#ifndef UI_LABEL_FONT_SLOT
#define UI_LABEL_FONT_SLOT UI_FONT_DEFAULT
#endif
static QueueHandle_t events;
static ui_rt_t ui;
extern void board_ui_error(int error);
int ui_task_init(const ui_pack_t *pack,ui_lcd_fn submit,void *ctx,uint32_t initial_page) {
    int rc;
    if(events)return UI_BAD;
    rc=ui_rt_init(&ui,pack,ui_scenes,UI_SCENE_COUNT,submit,ctx);
    if(rc)return rc;
    rc=ui_rt_show(&ui,initial_page);
    if(rc)return rc;
    events=xQueueCreate(12,sizeof(ui_event_t));
    return events?UI_OK:UI_IO;
}
int ui_post(const ui_event_t *event) {
    if(!event||!events)return UI_BAD;
    return xQueueSend(events,event,0)==pdPASS?UI_OK:UI_QUEUE_FULL;
}
static int dispatch(ui_event_t *e) {
    switch(e->type) {
    case EVT_SHOW:return ui_rt_show(&ui,e->page_id);
    case EVT_KEY:return ui_rt_key(&ui,e->a);
    case EVT_TIME:return ui_rt_time(&ui,e->a,e->b);
    case EVT_POWER:return ui_rt_battery(&ui,e->a);
    case EVT_PIN_LENGTH:return ui_rt_pin(&ui,e->a);
    case EVT_TEXT:e->text[64]=0;return ui_rt_label(&ui,e->text,UI_LABEL_FONT_SLOT);
    default:return UI_BAD;
    }
}
void UI_Task(void *arg) {
    ui_event_t e;
    int rc=UI_PENDING;
    (void)arg;
    for(;;) {
        if(rc==UI_IDLE && xQueueReceive(events,&e,portMAX_DELAY)==pdPASS) {
            rc=dispatch(&e);
            if(rc<0)board_ui_error(rc);
        }
        rc=ui_rt_flush(&ui,8);
        if(rc<0){board_ui_error(rc);vTaskDelete(NULL);return;}
        if(rc==UI_QUEUE_FULL || rc==UI_PENDING)vTaskDelay(1);
    }
}
