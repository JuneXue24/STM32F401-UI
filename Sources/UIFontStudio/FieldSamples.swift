#if os(macOS)
import SwiftUI
import UIResourceCore

struct FieldSamples: View {
    @Binding var values: PreviewValues
    let slot: Int
    let enabled: Bool
    let warnings: [String]
    let expansion: LiveField?
    let apply: (LiveField) -> Void

    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            if enabled {
                switch slot {
                case 0:
                    HStack {
                        Stepper("\(values.hour) 时",value:$values.hour,in:0...23)
                        Stepper("\(values.minute) 分",value:$values.minute,in:0...59)
                    }
                case 1:
                    Stepper("电量 \(values.battery)%",value:$values.battery,in:0...100)
                case 2:
                    Stepper("密码 \(values.pinLength) 位",value:$values.pinLength,in:0...12)
                default:
                    TextField("最多 16 个码点",text:$values.label)
                }
            }
            HStack {
                Button("长样例") {
                    values.hour = 23
                    values.minute = 59
                    values.battery = 100
                    values.pinLength = 12
                }.help("切换到 23:59、100% 电量和 12 位密码，保留动态文本")
                Button("重置样例") { values = PreviewValues() }
            }
            ForEach(warnings,id:\.self) { warning in
                Label(warning,systemImage:"exclamationmark.triangle.fill")
                    .foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)
            }
            if let box = expansion {
                Button("扩展至 \(box.width)×\(box.height) px") { apply(box) }
                    .help("修改当前字段框，超出屏幕时向左或向上移动")
            }
            Text("样例不写入工程或静态导出。扩展字段框会修改工程。")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }.controlSize(.small)
    }
}
#endif
