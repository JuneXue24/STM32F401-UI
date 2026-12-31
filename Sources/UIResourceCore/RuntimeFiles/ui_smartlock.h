#ifndef UI_SMARTLOCK_H
#define UI_SMARTLOCK_H
#include "ui_bindings.h"
#include "ui_sl_events.h"
#ifdef __cplusplus
extern "C" {
#endif
typedef struct {
    void *ctx;
    /* Called for accepted 0..9, DEL or CLEAR. Business code owns credential storage. */
    void (*edit)(void *ctx,unsigned key);
    ui_verify_fn verify;
    void (*report)(void *ctx,int status);
} ui_sl_hooks_t;
int ui_sl_init(const ui_sl_hooks_t *hooks);
int ui_sl_sample(void);
int ui_sl_flush(unsigned rows);
int ui_sl_time(unsigned hour,unsigned minute);
int ui_sl_battery(unsigned percent);
int ui_sl_home(void);
uint32_t ui_sl_page(void);
/* Call from the UI owner only. Events change display state, never authorization. */
int ui_sl_event(unsigned event);
void ui_sl_task(void *hooks);
typedef struct {
    ui_sl_hooks_t hooks;
    unsigned (*poll)(void *ctx); /* nonblocking: return 0 when empty */
} ui_sl_event_config_t;
void ui_sl_event_task(void *config);
#ifdef __cplusplus
}
#endif
#endif
