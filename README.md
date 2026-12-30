# STM32F401-UI · UI Font Studio v0.10.0 开发版

面向 Apple Silicon Mac 的字库与嵌入式 UI 设计工具。使用 SwiftUI 编辑页面、生成 RGB565 资源，并配套 STM32F401 的 C99 运行时和串口接收示例。

使用 macOS 13 或更高版本及 Swift 5.9+，在 Xcode 打开根目录的 Package.swift。开发流程见 [AGENTS.md](AGENTS.md)，固件接入见 [屏幕配置](Docs/Displays.md) 和 [运行时](Docs/Runtime.md)。

在 Xcode 中选择 UIFontStudio 和 My Mac，按 ⌘R。完整本机回归请执行 bash Run.command。上一版操作手册和屏幕说明见 Docs/V0.9-README.md 与 Docs/Displays.md。

## 首批功能验收

1. 打开 Examples/LiveDoor.uifstudio 的副本，按 ⇧⌘E。选择图层，在属性面板中选择对齐到画布，检查左右、上下和两个居中选项。
2. 移动图层到距离画布边缘 3 像素以内，检查边缘吸附。相邻可见图层支持对齐和贴边。关闭吸附可精确移动。
3. 完成一次拖动后按 ⌘Z 和 ⇧⌘Z，检查一次操作还原整次拖动。撤销和重做使用系统文档历史。
4. 点击翻页预览，使用左右方向键切页，Esc 返回。核对编辑页未变化。预览只合成静态内容。
5. 用 Examples/WideDoor.uifstudio 副本复查横屏右侧对齐。保存并重新打开文档。

本批次没有修改固件、文件格式或串口协议。组件库和动态交互模拟尚未加入。Mac 编译与实测结果以本机日志为准。
