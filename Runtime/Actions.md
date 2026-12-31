# STM32F401 按键与页面交互接入

将 ui_actions.c、ui_pages.c、ui_runtime.c、ui_pack.c 加入工程，保留同目录的头文件和 ui_actions_impl.inc。后者由 ui_actions.c 引入，不单独编译。ui_actions.json 是供人和主机工具核对的映射表，不写入 Flash。没有交互需求时可以继续使用原来的 ui_rt_init。

## PageFlow 示例

以下代码展示 UI 层的调用位置。板级程序负责初始化和校验资源包、提供 LCD 行发送回调、扫描按键、去抖和处理凭证。不要在中断里执行渲染。请在同一个 UI 任务中串行操作以下对象。

```c
#include "ui_bindings.h"
static ui_rt_t ui;
static ui_actions_t flow;

int display_start(const ui_pack_t *pack, ui_lcd_fn lcd, void *ctx) {
    return ui_actions_init(&flow, &ui, pack, lcd, ctx);
}

int open_pin_page(void) {
    return ui_actions_key(&flow, UI_ACTION_03000002_03, UI_ACT_PRESS, NULL, NULL);
}

int keypad_event(unsigned key, ui_verify_fn verify, void *ctx) {
    return ui_actions_key(&flow, UI_ACTION_03000000_03, key, verify, ctx);
}

int refresh_display(void) {
    return ui_rt_flush(&ui, 5);
}
```

- 宏来自 ui_bindings.h，对应当前导出版本的页面 ID 和图层序号。请核对 ui_actions.json 中的 symbol、action、page、slot、kind、target 和矩形。slot 按本页图层从底向上自 1 计数。排序页面保留映射，增删页面或调整图层后须重新导出整套文件、核对按键并重新编译。不要保存裸编号。
- 用业务代码把实际按键映射到宏。普通按钮发送 UI_ACT_PRESS。键盘传整数 0～9、UI_ACT_DEL、UI_ACT_CLEAR 或 UI_ACT_OK。不得直接传 ASCII 数字。所有同页键盘共享一个位数计数。切页用 ui_actions_nav 配合 UI_KEY_HOME、UI_KEY_NEXT、UI_KEY_PREVIOUS。不要混用 ui_rt_show、ui_rt_key 或重复初始化同一运行时。
- 操作成功返回 UI_OK。错误页、隐藏控件、未连接目标返回 UI_NOT_FOUND，按键类型错误返回 UI_BAD。按 OK 时位数不足返回 UI_ACT_INCOMPLETE，超过六位返回 UI_ACT_LIMIT。事件发送后继续调用 ui_rt_flush，直到 UI_IDLE。UI_QUEUE_FULL 时等队列空闲再试。LCD 回调必须在返回 UI_OK 前复制行数据，不能直接异步持有行指针。
- 密码框动态圆点使用原有行缓冲，按密码框边界局部重绘。圆点在其他图层和动态字段之上绘制，布局时请独立留出该区域。进度条保持初始值。按键事件不模拟触摸命中或按压动画。

## 业务验证

UI 只保存输入位数，不保存密码。业务层独立维护凭证输入、删除、清空和超时，确保只接受 UI 当前页有效的事件。满六位并收到 OK 且存在目标时，同步调用 int verify(void *ctx, uint32_t page, unsigned action)。仅返回 1 才跳页。空回调或其他返回值均返回 UI_ACT_DENIED。此回调不可重入 UI。提交六位、切页、取消、超时或异常时同步清除业务输入，超时可发送 UI_ACT_CLEAR。

页面跳转只控制显示，不能作为授权结果。HOME、前后翻页及普通按钮也能到达任意配置页面。真实开锁必须由独立的业务验证和执行机构控制逻辑决定。现有 ui_task.example.c 使用旧的静态翻页入口，如需交互应在原 UI 任务中替换初始化和事件分发，不能同时启动两套 UI。
