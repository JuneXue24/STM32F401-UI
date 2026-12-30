#ifndef UI_TASK_EXAMPLE_H
#define UI_TASK_EXAMPLE_H
#include "ui_pages.h"
enum { EVT_KEY, EVT_TIME, EVT_POWER, EVT_PIN_LENGTH, EVT_TEXT, EVT_SHOW };
typedef struct {
    uint8_t type,a,b;
    uint32_t page_id;
    char text[65];
} ui_event_t;
int ui_task_init(const ui_pack_t *,ui_lcd_fn,void *,uint32_t initial_page);
int ui_post(const ui_event_t *);
void UI_Task(void *);
#endif
