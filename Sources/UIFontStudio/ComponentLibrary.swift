import SwiftUI
import UIResourceCore

struct ComponentLibrary: View {
    @Binding var project: StudioProject
    let inserted: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var query = ""
    @State private var error = ""
    @State private var preview: Raster?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("组件库").font(.title2.bold())
                Spacer()
                Button("完成") { dismiss() }.studioAction().keyboardShortcut(.cancelAction)
            }
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8).fill(Color(white: 0.14))
                    if let preview { Thumb(raster: preview).padding(8) }
                }.frame(width: 112, height: 88)
                VStack(alignment: .leading, spacing: 8) {
                    if let preview {
                        Text("当前画面 · \(preview.width) × \(preview.height) 像素").bold()
                        Text("合并可见图层和手绘，保留透明区域。背景色与动态字段不保存。")
                            .font(.caption).foregroundStyle(.secondary)
                        HStack {
                            TextField("组件名称（1～48 字，不能重名）", text: $name)
                            Button("保存组件") {
                                do {
                                    try project.saveComponent(named: name)
                                    name = ""
                                    query = ""
                                    error = ""
                                } catch { self.error = error.localizedDescription }
                            }.studioAction(primary: true).disabled(!project.availableComponentName(name))
                        }
                    } else {
                        Text("当前页面没有可保存的内容").bold()
                        Text("先添加图层或手绘，也可以直接插入下方组件。").foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            HStack {
                Text("交互控件").bold()
                ForEach(ControlKind.allCases,id:\.self) { kind in
                    Button(kind.rawValue) {
                        let layer = PageLayer(control:PanelControl(kind),display:project.display)
                        project.page.layers.append(layer)
                        inserted(layer.id)
                        dismiss()
                    }.disabled(project.page.layers.count >= 64)
                }
            }
            Text("在图层属性中设置跳转。交互仅用于 Mac 预览，保存为普通组件或导出页面时仅保留初始像素。")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            HStack {
                StudioSearch(prompt: "搜索组件名称或分类", query: $query)
                Text("图层 \(project.page.layers.count) / 64").monospacedDigit()
            }
            if project.page.layers.count >= 64 { Text("图层已满，请先删除一个图层。").foregroundStyle(.orange) }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 14) {
                    ForEach(project.components.reversed().filter {
                        query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.category.contains(query)
                    }) { asset in
                        Button {
                            do {
                                let id = try project.insertComponent(asset.id)
                                inserted(id)
                                dismiss()
                            } catch { self.error = error.localizedDescription }
                        } label: {
                            VStack(spacing: 5) {
                                Thumb(raster: asset.raster).frame(width: 120, height: 54)
                                    .padding(6).background(Color(white: 0.14), in: RoundedRectangle(cornerRadius: 8))
                                Text(asset.name).lineLimit(1)
                                Text("\(asset.category) · \(asset.raster.width)×\(asset.raster.height)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }.buttonStyle(.plain).help("插入 " + asset.name).disabled(project.page.layers.count >= 64)
                    }
                }
            }
        }.padding(20).frame(width: 640, height: 510)
        .onAppear {
            do { preview = try project.page.componentImage(project.assets) }
            catch { self.error = error.localizedDescription }
        }
    }
}
