#ifndef UI_SMARTLOCK_H
#define UI_SMARTLOCK_H
#include "ui_bindings.h"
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
int ui_sl_home(void);
uint32_t ui_sl_page(void);
void ui_sl_task(void *hooks);
#ifdef __cplusplus
}
#endif
#endif
