#if os(macOS)
import SwiftUI
import UIResourceCore

struct FieldSamples: View {
    @Binding var values: PreviewValues
    @Binding var project: StudioProject
    @State private var editingList = false
    let slot: Int
    let field: LiveField
    let display: UIResourceCore.Display
    let fit: FieldFit
    @State private var anchor = FieldAnchor.leading
    let warnings: [String]
    let expansion: LiveField?
    let apply: (LiveField) -> Void

    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            if field.enabled {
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
                    HStack {
                        if values.labels.count > 1 {
                            Picker("画布样例",selection:Binding(get:{ values.selectedLabel },set:{ values.selectLabel($0) })) {
                                ForEach(values.labels.indices,id:\.self) { i in
                                    Text("\(i+1) · " + String(values.labels[i].prefix(16))).tag(i)
                                }
                            }.labelsHidden()
                        } else {
                            TextField("最多 16 个码点",text:$values.label)
                        }
                        Button("样例列表") { editingList = true }
                    }.sheet(isPresented:$editingList) {
                        LabelSamplesView(values:$values,project:$project,field:field)
                    }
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
            if field.enabled { sizing }
            ForEach(warnings,id:\.self) { warning in
                Label(warning,systemImage:"exclamationmark.triangle.fill")
                    .foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)
            }
            if let box = expansion {
                Button("扩展至 \(box.width)×\(box.height) px") { apply(box) }
                    .help("修改当前字段框，超出屏幕时向左或向上移动")
            }
            Text("样例不写入工程或静态导出。调整字段框会修改工程。")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }.controlSize(.small)
    }

    @ViewBuilder private var sizing: some View {
        if let problem = fit.problem {
            if warnings.isEmpty || slot == 3 { Text(problem).foregroundStyle(.orange).lineLimit(3).help(problem) }
        } else {
            let scope = ["全天时间","0–100% 电量","0–12 位密码","\(values.labels.count) 条文本"][slot]
            let small = fit.width > field.width || fit.height > field.height
            let size = "\(fit.width)×\(fit.height) px"
            Text("\(scope)需要 \(size)")
                .font(.caption.monospacedDigit()).foregroundStyle(small ? Color.orange : .secondary)
            if let box = fit.fitted(field,on:display,anchor:anchor) {
                if box.width != field.width || box.height != field.height {
                    Picker("保留位置",selection:$anchor) {
                        ForEach(FieldAnchor.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).help("调整宽度时尽量保持左侧、中心或右侧位置，超出屏幕时向内移动")
                    Button("适配至 \(size)") { apply(box) }
                        .help("调整字段宽高，可能缩小原有留白。调整后请检查字段重叠。")
                }
            } else {
                Text("当前屏幕放不下，请缩短内容或调整显示方案。")
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)
            }
        }
    }
}
#endif
