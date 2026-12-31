# STM32F401 · UI Runtime 0.9 · 240×240 RuntimeKit 示例

## 可选交互模块

以下步骤适用于原有静态翻页示例。v0.23.0 新导出的工程可按 [Actions.md](../Runtime/Actions.md) 使用 ui_actions_init 和 ui_actions_nav 代替原初始化和导航调用。请由业务层处理验证、实际按键和电机，保留单一 UI 任务。

## 接入顺序

1. 把 ui_pack.c、ui_runtime.c、ui_pages.c 和配套头文件（含 ui_display.h）加入固件。用本包的 ui_assets.h 与 ui_assets.bin。若已有同名库请统一版本，避免重复编译。可选的 ui_task.example.c/h 依赖项目的 FreeRTOS。无需 Mac 端编译器源码。
2. 参考双页包占 51,504 B。默认地址 0x200000，范围 [0x200000, 0x20C930)，涉及 13 个 4 KiB 扇区，最后一个扇区结束于 0x20D000（不含）。该位置与此前默认动画包和静态库冲突。先备份并核对分区，使用资源库设置重新分配基址，保留擦除对齐余量。
3. 按下例接入 SPI Flash 读取和 LCD 行发送回调。读取回调用相对于包首的偏移；绝对地址为 UI_PACK_SUGGESTED_BASE 加偏移。LCD 数据为 RGB565 高字节在前，不包含窗口指令。窗口为 [x,x+width-1] × [y,y]。返回 UI_OK 前必须完成发送或将数据复制到有序 DMA 队列的独立缓冲。不能保存运行时行指针供后续 DMA 使用。队列满时未接收任何字节，返回 UI_QUEUE_FULL，下次 flush 会重新合成并尝试同一行。负值为错误。
4. 页面仅负责显示。不要用按键切页判断身份验证成功或控制电机。应由现有门锁状态机决定何时展示开锁成功。初始化载入第一张页面；真实门锁应在首次 flush 前按真实状态调用 ui_rt_show。

```c
#include "ui_pages.h"
#include "ui_assets.h"
static ui_pack_t pack;
static ui_rt_t ui;
extern int board_flash_read(uint32_t addr, uint8_t *data, uint32_t len);
extern int board_lcd_copy(void *ctx, uint16_t x, uint16_t y,
                          uint16_t width, const uint8_t *rgb);
static int flash(void *ctx, uint32_t off, uint8_t *dst, uint32_t len) {
    (void)ctx;
    return board_flash_read(UI_PACK_SUGGESTED_BASE + off, dst, len);
}
int display_init(void) {
    int rc = ui_pack_open(&pack, flash, NULL, UI_PACK_BYTES);
    if (!rc) rc = ui_pack_verify(&pack, ui.row, sizeof ui.row);
    if (!rc) rc = ui_rt_init(&ui, &pack, ui_scenes, UI_SCENE_COUNT, board_lcd_copy, NULL);
    if (!rc) rc = ui_rt_show(&ui, UI_SCENE_03000002);
    if (!rc) rc = ui_rt_time(&ui, 9, 58);
    if (!rc) rc = ui_rt_battery(&ui, 85);
    if (!rc) rc = ui_rt_pin(&ui, 4);
    if (!rc) rc = ui_rt_label(&ui, "Hello", UI_FONT_DEFAULT);
    return rc;
}
int display_poll(void) { return ui_rt_flush(&ui, 8); }
```

## 更新规则

- 使用静态或长期存活的上下文，不在小任务栈中创建整个运行时。主机 sizeof(ui_rt_t) 为 3120 B，目标 ABI 可能不同。另预留临时字形表、解码和驱动栈。未使用整屏帧缓冲。所有调用由同一任务串行执行。
- ui_rt_flush 每次最多提交指定行数。UI_IDLE 表示当前无待更新行，UI_PENDING 仍有剩余，UI_QUEUE_FULL 稍后重试，负值应处理错误。LCD 队列仍可能有未发送数据。变更区域合并为外接矩形，从 Flash 还原背景行，再按时间、电量、密码、文本顺序重叠合成并裁切输出。每行读取的背景宽度为 UI_SCREEN_W。默认时间框 60×14，对 LCD 提交 1680 B，相同值再次设置不产生新的刷新。重绘期间尽量避免持续重置字段。
- ui_rt_key 支持 UI_KEY_NEXT、UI_KEY_PREVIOUS、UI_KEY_HOME，按页面列表顺序循环，不要求 ID 连续。切页会清空动态显示内容，需重新提交实际字段。ui_rt_pin 仅接受 0～12 的长度，0 擦除，显示星号。不会接收或校验真实密码。
- ui_rt_label 接收以零结尾的 UTF-8 字符串，每行最多 16 个 Unicode 标量，使用 UI_FONT_DEFAULT 或 ui_fonts.json 指定的 slot。缺字或未启用字段返回 UI_NOT_FOUND。无效编码、超长、放不下或参数错误返回 UI_BAD，保留旧值。空字符串用于清除。参考包内 PixelDemo 只为字母 A 提供 14 与 28 px 两个 A8 示例，slot 为 0 和 1。测试中文时使用内置 UI_FONT_DEFAULT，例如“开锁成功”。请确保源文件编译后的字符串为 UTF-8。
- 可选 FreeRTOS 模式先打开并验证 pack，再调用 ui_task_init(&pack, board_lcd_copy, NULL, UI_SCENE_03000002)，成功后创建 UI_Task。使用 ui_post 发送结构体副本，示例队列深度 12。EVT_TIME 使用 a、b 表示时分，EVT_POWER 和 EVT_PIN_LENGTH 使用 a，EVT_TEXT 用 text，EVT_SHOW 用 page_id，EVT_KEY 用 a。任务端需实现 board_ui_error。ui_post 仅供任务上下文，检查满队列返回值。不要再从其他任务直接刷新相同 LCD。该示例未提供板级驱动或实际 DMA 初始化。
