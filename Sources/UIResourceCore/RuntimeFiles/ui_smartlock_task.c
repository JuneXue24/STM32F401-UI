#include "FreeRTOS.h"
#include "task.h"
#include "ui_smartlock.h"

/* Single UI owner. The caller keeps hooks and context alive for the task lifetime. */
void ui_sl_task(void *arg) {
    const ui_sl_hooks_t *hooks=(const ui_sl_hooks_t *)arg;
    TickType_t last,period=pdMS_TO_TICKS(10);
    int rc=ui_sl_init(hooks);
    if(!period)period=1;
    last=xTaskGetTickCount();
    while(!rc) {
        TickType_t now=xTaskGetTickCount();
        if((TickType_t)(now-last)>=period) {
            int event=ui_sl_sample();
            last=now;
            if(event && hooks && hooks->report)hooks->report(hooks->ctx,event);
        }
        rc=ui_sl_flush(8);
        if(rc<0)break;
        rc=UI_OK;
        vTaskDelay(1);
    }
    if(hooks && hooks->edit)hooks->edit(hooks->ctx,UI_ACT_CLEAR);
    if(hooks && hooks->report)hooks->report(hooks->ctx,rc);
    vTaskDelete(NULL);
}
