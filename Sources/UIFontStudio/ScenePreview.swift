#if os(macOS)
import SwiftUI
import UIResourceCore

struct ScenePreview: View {
    let project: StudioProject
    @State var position: Int
    @State private var dynamic = true
    @State private var values = PreviewValues()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let sheet = project.sheets[position]
        VStack(spacing:16) {
            HStack {
                Text(sheet.title).font(.title2.bold())
                Spacer()
                Text(project.display.label).monospacedDigit()
                Button("完成") { dismiss() }.studioAction().keyboardShortcut(.cancelAction)
            }
            if let result = try? sheet.content.preview(project.assets, values: dynamic ? values : nil) {
                let raster = result.image
                let scale = min(1.5, 360 / CGFloat(raster.height))
                Thumb(raster:raster)
                    .frame(width:CGFloat(raster.width)*scale,height:CGFloat(raster.height)*scale)
                    .background(.black)
                if !result.warnings.isEmpty {
                    Text(result.warnings.joined(separator: " · ")).font(.caption).foregroundStyle(.orange)
                }
            } else { Text("页面合成失败") }
            HStack {
                Button("上一页") { position -= 1 }
                    .keyboardShortcut(.leftArrow,modifiers:[]).disabled(position == 0)
                Text("\(position+1) / \(project.sheets.count)").monospacedDigit()
                Button("下一页") { position += 1 }
                    .keyboardShortcut(.rightArrow,modifiers:[]).disabled(position+1 >= project.sheets.count)
            }.padding(8).studioSurface()
            Divider()
            let fields = sheet.content.fields
            if fields.contains(where: { $0.enabled }) {
                Toggle("模拟动态字段 · 仅预览", isOn: $dynamic).toggleStyle(.switch)
                if dynamic {
                    HStack {
                        if fields[0].enabled {
                            Stepper("时 \(values.hour)", value: $values.hour, in: 0...23)
                            Stepper("分 \(values.minute)", value: $values.minute, in: 0...59)
                        }
                        if fields[1].enabled {
                            Stepper("电量 \(values.battery)%", value: $values.battery, in: 0...100)
                        }
                        if fields[2].enabled {
                            Stepper("密码 \(values.pinLength) 位", value: $values.pinLength, in: 0...12)
                        }
                    }.monospacedDigit()
                    if fields[3].enabled {
                        TextField("动态文本（默认字库）", text: $values.label)
                    }
                }
            } else {
                Text("本页未启用动态字段").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(20).frame(width:540)
    }
}
#endif
