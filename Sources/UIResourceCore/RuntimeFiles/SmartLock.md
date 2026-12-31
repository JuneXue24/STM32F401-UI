# XYD SmartLock · STM32F401RET6 · 240 × 240

这是应用层接入代码，需配合现有门锁工程中的 W25Q64、LCD、DMA、触摸与 FreeRTOS 驱动。包内没有启动文件、板级驱动或可直接烧录的 HEX。

## 接入

1. 将导出根目录和 SmartLock 子目录加入头文件路径。编译 ui_pack.c、ui_runtime.c、ui_pages.c、ui_actions.c 和 SmartLock/ui_smartlock.c。保留同包的头文件与 .inc。FreeRTOS 方式再加入 ui_smartlock_task.c，不要同时启动旧 ui_task.example.c。
2. 在现有工程完成时钟、SPI、触摸 I²C、Flash、LCD 和 DMA 初始化后再启动 UI。复用 W25Q64_Init、LCD_Pin_Init、LCD_Init、DMA_SPI2_Init 和 TouchKey_Init，避免重复初始化。背光沿用原有设置。
3. 对照 ui_assets.h 核实 Flash 地址和长度，检查是否与已有字库、图片及其他分区冲突。此适配层仅读取，不负责擦写。头部长度、UIF2 版本、生成时的 CRC 及包内数据校验通过后才显示。更新映射时同步更新 .inc、场景表及 BIN。
4. 将按键扫描、渲染和业务事件串行交给同一个 UI 任务。避免与原触摸扫描或刷屏任务并行访问设备。若其他任务共用总线，需由工程层统一调度或加锁。不要在中断内调用这些接口。

## 轮询或任务

裸机在初始化后调用一次 ui_sl_init(&hooks)，检查返回值。每 10 ms 调用一次 ui_sl_sample，主循环调用 ui_sl_flush(8) 按行提交，返回 UI_PENDING 时继续，负值需处理。ui_sl_home 可清空输入并回到首页。ui_sl_page 返回当前页面 ID，未就绪返回 0。

FreeRTOS 方式仅创建一个 ui_sl_task，参数指向长期有效的 ui_sl_hooks_t，任务内部自行初始化。按工程配置选优先级与栈深，实测高水位后再定值。任务中 vTaskDelay(1) 以系统 tick 为单位。完整包校验可能较慢，启动时须考虑看门狗。LCD 错误会报告并结束任务，需由业务层处理恢复。采样错误经 report 回调上报，勿在回调中阻塞或重入。

## 触摸与业务

- 沿用本机 TouchKey_ReadData(BUTTON_STA,2,...) 的两字节位图。两次稳定释放后才接受下一次稳定单键，拒绝多按及未知位。读取失败清空输入。连续 1500 次采样无有效输入会清空位数，约 15 秒，实际时长随任务调度变化。业务超时必须由业务层独立维护。
- keys.json 按页列出映射。无键盘页先保留手动指定键（同键从底到顶首个可见绑定生效），跳过显式不分配的按钮，再按可见按钮顺序从 1～9、0、*、# 中自动分配剩余键。更改绑定后即使 BIN 没变也需重新编译映射。含数字键盘的页面将全部按键交给首个可见键盘，* 删除、# 确认，其余控件保持未分配。编辑后需重新核对。PageFlow 首页 1 进入密码页，2 查看电量，两个结果页均按 1 返回。
- hooks.edit 接收 UI 接受的数字、UI_ACT_DEL 与 UI_ACT_CLEAR，由业务层在自己的上下文维护输入。hooks.verify 在六位确认时同步调用，只有回传 1 才跳页。未同时提供 edit 与 verify 时拒绝确认。初始化、确认完成、取消和异常等路径会通知清空。hooks.report 可接收错误码。不要记录原始数字。返回首页或重新初始化前也应由业务层清理敏感状态。适配层不驱动电机，显示页面不能作为授权依据。

## 接口边界

SPI1 读取使用 W25Q64_ReadData(绝对地址,长度,目标)，原函数无错误返回，运行中的总线故障需要在驱动层处理。ST7789 使用 LCD_Address_Set 闭区间窗口，PB14 数据模式、PB12 片选。SPI2_DMA_Transfer 使用 DMA1 Stream4 通道 0 的阻塞发送，完成后才复用行缓冲。若改为异步驱动，必须另行复制并管理 DMA 缓冲生命周期。原驱动无超时的等待循环仍需在板级处理。

ARMCC 5 路径直接包含原工程 dma.h 和 CY8CMBR3116.h。其他编译器按原型连接 SPL 函数，需定义 STM32F401xx 和 USE_STDPERIPH_DRIVER。FreeRTOS 的 portmacro.h 必须与实际编译器匹配。
