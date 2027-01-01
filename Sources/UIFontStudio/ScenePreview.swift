#if os(macOS)
import SwiftUI
import UIResourceCore

struct ScenePreview: View {
    let project: StudioProject
    @State var position: Int
    @State private var session = ControlSession()
    @State private var dynamic = true
    @State private var values = PreviewValues()
    @Environment(\.dismiss) private var dismiss

    private func interaction(_ page: StudioPage, scale: CGFloat) -> some Gesture {
        func hit(_ p: CGPoint) -> ControlHit? {
            page.controlHit(x:Int(floor(p.x/scale)),y:Int(floor(p.y/scale)),assets:project.assets)
        }
        return DragGesture(minimumDistance:0)
            .onChanged { event in
                let start = hit(event.startLocation)
                session.pressed = start == hit(event.location) ? start : nil
            }
            .onEnded { event in
                let end = hit(event.location)
                guard end == hit(event.startLocation) else { session.pressed = nil; return }
                if let target = session.release(end,on:page),
                   let index = project.sheets.firstIndex(where:{ $0.id == target }) {
                    position = index
                }
            }
    }

    var body: some View {
        let sheet = project.sheets[position]
        VStack(spacing:16) {
            HStack {
                Text(sheet.title).font(.title2.bold())
                Spacer()
                Text(project.display.label).monospacedDigit()
                Button("完成") { dismiss() }.studioAction().keyboardShortcut(.cancelAction)
            }
            if let result = try? sheet.content.preview(project.assets, values: dynamic ? project.previewValues(values) : nil, session:session) {
                let raster = result.image
                let scale = min(1.5, 360 / CGFloat(raster.height))
                Thumb(raster:raster)
                    .frame(width:CGFloat(raster.width)*scale,height:CGFloat(raster.height)*scale)
                    .background(.black)
                    .contentShape(Rectangle())
                    .gesture(interaction(sheet.content,scale:scale))
                if sheet.content.layers.contains(where: { $0.visible && $0.control != nil }) {
                    HStack {
                        Text(session.message).font(.caption)
                        Button("重置预览") { session = ControlSession() }
                    }
                }
                if let bar = sheet.content.layers.first(where: { $0.visible && $0.control?.kind == .progress })?.control {
                    HStack {
                        Text("模拟进度 \(session.progress ?? bar.percent)%")
                        Slider(value:Binding(get: { Double(session.progress ?? bar.percent) },
                                             set: { session.progress = Int($0) }),in:0...100,step:1)
                    }
                }
                if !result.warnings.isEmpty {
                    Text(result.warnings.joined(separator: " · ")).font(.caption).foregroundStyle(.orange)
                }
            } else { Text("页面合成失败") }
            HStack {
                Button("上一页") { session = ControlSession(); position -= 1 }
                    .keyboardShortcut(.leftArrow,modifiers:[]).disabled(position == 0)
                Text("\(position+1) / \(project.sheets.count)").monospacedDigit()
                Button("下一页") { session = ControlSession(); position += 1 }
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
                        TextField("动态文本", text: $values.label)
                    }
                }
            } else {
                Text("本页未启用动态字段").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(20).frame(width:540)
    }
}
#endif
