#if os(macOS)
import SwiftUI
import UIResourceCore

struct ScenePreview: View {
    let project: StudioProject
    @State var position: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let sheet = project.sheets[position]
        VStack(spacing:16) {
            HStack {
                Text(sheet.title).font(.title2.bold())
                Spacer()
                Text(project.display.label).monospacedDigit()
                Button("完成") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            if let raster = try? sheet.content.render(project.assets) {
                Thumb(raster:raster)
                    .frame(width:CGFloat(raster.width)*1.5,height:CGFloat(raster.height)*1.5)
                    .background(.black)
            } else { Text("页面合成失败") }
            HStack {
                Button("上一页") { position -= 1 }
                    .keyboardShortcut(.leftArrow,modifiers:[]).disabled(position == 0)
                Text("\(position+1) / \(project.sheets.count)").monospacedDigit()
                Button("下一页") { position += 1 }
                    .keyboardShortcut(.rightArrow,modifiers:[]).disabled(position+1 >= project.sheets.count)
            }
            Text("静态页面预览 · 不含固件动态字段").font(.caption).foregroundStyle(.secondary)
        }.padding(20).frame(width:540)
    }
}
#endif
