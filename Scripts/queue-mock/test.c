#include "FreeRTOS.h"
#include "queue.h"
#include "task.h"
#include "ui_task.example.h"
#include "ui_assets.h"
#include <assert.h>
#include <setjmp.h>
#include <stdio.h>
#include <string.h>
static jmp_buf finish;
static ui_event_t items[12];
static unsigned count,head,rows;
static ui_pack_t pack;
static uint8_t scratch[480];
QueueHandle_t xQueueCreate(unsigned n,unsigned size) {
    assert(n==12 && size==sizeof *items);return items;
}
int xQueueSend(QueueHandle_t h,const void *event,unsigned timeout) {
    assert(h==items && !timeout);
    if(count==12)return 0;
    memcpy(items+count++,event,sizeof *items);
    return pdPASS;
}
int xQueueReceive(QueueHandle_t h,void *event,unsigned timeout) {
    assert(h==items && timeout==portMAX_DELAY);
    if(head==count)longjmp(finish,1);
    memcpy(event,items+head++,sizeof *items);
    return pdPASS;
}
void vTaskDelay(unsigned n){assert(n==1);}
void vTaskDelete(void *h){(void)h;assert(0);}
void board_ui_error(int rc){(void)rc;assert(0);}
static int rd(void *ctx,uint32_t off,uint8_t *dst,uint32_t len) {
    FILE *f=ctx;
    return fseek(f,(long)off,SEEK_SET)||fread(dst,1,len,f)!=len?-1:0;
}
static int submit(void *ctx,uint16_t x,uint16_t y,uint16_t w,const uint8_t *row) {
    (void)ctx;
    assert(x+w<=240 && y<240 && row);
    rows++;return UI_OK;
}
int main(int argc,char **argv) {
    ui_event_t e={0};
    FILE *f;
    assert(argc==2);
    f=fopen(argv[1],"rb");assert(f);
    assert(!ui_pack_open(&pack,rd,f,UI_PACK_BYTES));
    assert(!ui_pack_verify(&pack,scratch,sizeof scratch));
    assert(!ui_task_init(&pack,submit,NULL,0x03000002u));
    e.type=EVT_TIME;e.a=9;e.b=58;assert(!ui_post(&e));
    e.type=EVT_POWER;e.a=60;assert(!ui_post(&e));
    e.type=EVT_PIN_LENGTH;e.a=4;assert(!ui_post(&e));
    e.type=EVT_TEXT;strcpy(e.text,"Hello");assert(!ui_post(&e));
    e.type=EVT_SHOW;e.page_id=0x03000000u;assert(!ui_post(&e));
    e.type=EVT_KEY;e.a=UI_KEY_NEXT;
    for(int i=0;i<7;i++)assert(!ui_post(&e));
    assert(ui_post(&e)==UI_QUEUE_FULL);
    if(!setjmp(finish))UI_Task(NULL);
    assert(head==12 && rows==9*240+14+14+14+32);
    fclose(f);
    puts("Mock RTOS queue: 12 events, full-queue handling and 2234 LCD rows passed");
    return 0;
}
