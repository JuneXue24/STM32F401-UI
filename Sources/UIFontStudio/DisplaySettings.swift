#if os(macOS)
import SwiftUI
import UIResourceCore

struct DisplaySettings: View {
    @Binding var project: StudioProject
    @Environment(\.dismiss) private var dismiss
    @State private var choice = UIResourceCore.Display.smartLock
    @State private var address = ""
    private var size: Int { 32 + (32+choice.frameBytes)*project.sheets.count }
    private var capacity: Int {
        guard let n=UInt32(address,radix:16),n<0x800000,n%4096==0 else { return 0 }
        return FlashPlan.capacity(at:Int(n),avoiding:project.flashReservations)
    }

    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            Label("屏幕与 Flash",systemImage:"display").font(.title2.bold())
            HStack(spacing:10) {
                ForEach(UIResourceCore.Display.allCases,id:\.self) { d in
                    Button { choice=d } label: {
                        VStack {
                            ZStack {
                                RoundedRectangle(cornerRadius:5)
                                    .fill(d==choice ? Color.accentColor : Color.secondary.opacity(0.16))
                                    .frame(width:CGFloat(d.width)/5,height:CGFloat(d.height)/5)
                                if d==choice { Image(systemName:"checkmark").foregroundStyle(.white) }
                            }.frame(width:72,height:72)
                            Text(d.label).font(.caption.monospacedDigit())
                        }.padding(8).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(d.label)
                }
            }.padding(8).studioSurface()
            Grid(alignment:.leading,horizontalSpacing:22,verticalSpacing:12) {
                GridRow { Text("输出"); Text("RGB565 · 单行 \(choice.width*2) B · 单帧 \(choice.frameBytes.formatted()) B") }
                GridRow { Text("硬件"); Text(choice == .smartLock ? "SmartLock · STM32F401 · ST7789" : "通用 SPI LCD · 由固件配置旋转方向和偏移") }
                GridRow { Text("W25Q64 基址"); TextField("十六进制，不含 0x",text:$address).textFieldStyle(.roundedBorder) }
                GridRow { Text("静态页面"); Text("\(project.sheets.count) 页 · 未压缩 \(size.formatted()) B") }
            }
            if capacity == 0 {
                Text("基址须按 4 KiB 对齐、小于 800000，且首扇区未被保留。").foregroundStyle(.red)
            } else {
                ProgressView(value:Double(min(size,capacity)),total:Double(capacity))
                Text("当前连续空间 \(capacity.formatted()) B，不代表可用分区。设备连接仍要求基址 ≥ 200000。").font(.caption)
            }
            if choice != project.display {
                Text("将等比缩放并居中当前工程的所有页面。手绘像素会重采样，缩小可能丢失细节。文字框保持原像素尺寸并限制在屏内，请复查重叠和文字宽度。").foregroundStyle(.orange)
            }
            Text("仅页面和页面运行时跟随屏幕配置。动画固定为 240 × 240，素材按原尺寸导出。").font(.caption)
            HStack {
                Button("恢复 SmartLock 默认值") { choice = .smartLock; address="200000" }
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("应用到全部页面") {
                    var batch=project
                    batch.resizePages(to:choice)
                    batch.baseHex=address
                    project=batch
                    dismiss()
                }.keyboardShortcut(.defaultAction).disabled(capacity==0)
            }
        }.padding(24).frame(width:610)
        .onAppear { choice=project.display;address=project.baseHex }
    }
}
#endif
