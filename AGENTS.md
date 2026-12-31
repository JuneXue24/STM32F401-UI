# STM32F401-UI 开发指南

适用仓库根目录及子目录。先检查 git status 和相关模块的文档，保留已有工作区改动。面向用户的说明、界面文字与验收结果使用中文，代码沿用所在模块的命名方式。

## 从任务定位代码

| 任务 | 入口 | 验证重点 |
| --- | --- | --- |
| Mac 窗口、文档、画布与预览 | Sources/UIFontStudio | 文档绑定、撤销、缩放、选择与翻页 |
| 图层布局、字形、工程与打包 | Sources/UIResourceCore | 坐标边界、旧工程读取、导出一致性 |
| 命令行导出 | Sources/UIResourceCLI | 与 Mac 端共用核心逻辑 |
| 编码、读取、播放、串口主机 | Firmware、Package.swift | C99 主机测试、二进制兼容性 |
| STM32 页面绘制与任务示例 | Runtime、Sources/UIResourceCore/RuntimeFiles | 行缓冲、局部刷新、背压与导出副本 |
| 参考工程与验收 | Examples、Tests、Scripts、Docs | 将预期数据与本次输出分开验证 |

## Mac 开发

从仓库根目录打开 Package.swift，选择 UIFontStudio 和 My Mac。Mac 端以 macOS 27.0 和 Xcode 27 为基线。打包后核对 Info.plist 与 Mach-O 最低系统版本，并检查降低透明度及增强对比度下的外观。

```bash
swift test
swift build --product UIFontStudio
```

Apple Silicon Mac 上运行 `bash Run.command` 做完整回归。此命令会运行 Release 测试、导出并比对参考资源、构建临时签名应用并启动，日志在 dist/build.log。仅需调试时使用上面的两条命令。

编辑器几何运算放在核心模块，添加 XCTest。用 LiveDoor 和 WideDoor 工程副本测试。检查不同倍率下的透明像素命中、隐藏图层、3 像素吸附边界与关闭吸附。一次拖动只提交一次文档变更。预览切页不应改变编辑页或写入工程。手动检查撤销、重做、保存后重开。

## 主机侧回归

在有 C99 编译器、Bash 和 Python 3 的 Linux 环境可按改动范围运行下列命令。串口脚本使用伪终端与模拟 Flash。

```bash
bash Scripts/check-reader.sh
python3 Scripts/check-codecs.py
bash Scripts/check-player.sh
bash Scripts/check-runtime.sh
python3 Scripts/check-displays.py
python3 Scripts/check-link.py
```

- 修改导出代码时检查 Runtime 和 Firmware 中的源文件与 RuntimeFiles 里的同名副本。对照 Scripts/runtime-fixture.py 核实复制关系。重新生成示例前先记录旧结果，检查差异原因，避免用新输出覆盖失败基准。保留 Noto 字体授权文件。
- 工程格式变化需说明版本和迁移路径。用旧版工程测试加载与再保存，核对资源 ID、长度、偏移、CRC 和字节序。UIF2 参考 Docs/UIF2.md，动画参考 Docs/Animation.md。
- 页面按工程尺寸计算。默认 240×240，另测 128×160、160×128、240×320、320×240。坐标须能表示大于 255 的值。动画目前固定 240×240。

## 固件与设备

- 目标为 STM32F401。保持 C99 接口，板级驱动与资源解析分离。避免依赖 F407 特有外设。核算行缓冲和任务栈，DMA 发送期间保证缓冲区有效。
- 按 Docs/Displays.md 选用一套完整示例。RuntimeKit 和 WideKit 默认共用 0x200000，切换时同步更新 ui_display.h、场景表、运行时和 BIN。修改结构体后清理旧对象再编译。
- 设备操作先阅读 Examples/RuntimeKit/DeviceLink.md。常规开发使用模拟器。对真实硬件写入、擦除或烧录前确认用户授权、设备型号、分区和备份。串口裸传与 UDL1 协议不可混用。

## 提交与交接

检查 git diff 和暂存清单。将有意维护的 Examples 参考文件与临时构建输出区分开，排除 .build、dist、个人 Xcode 配置、凭据和设备私有数据。修改使用流程时同步更新 README 或 Docs。

报告改动范围、实际执行的命令、结果与未验证项。分别说明 Linux 主机回归、Mac 构建、Swift 测试、界面验收和 STM32 实板验证。仅做语法解析时明确标注。推送后核对目标分支和提交 SHA。
