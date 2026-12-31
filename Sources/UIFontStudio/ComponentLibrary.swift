import SwiftUI
import UIResourceCore

struct ComponentLibrary: View {
    @Binding var project: StudioProject
    let inserted: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var scope = 0
    @State private var query = ""
    @State private var error = ""
    @State private var preview: Raster?

    private var matches: [Asset] {
        project.components.reversed().filter { asset in
            (scope == 0 || (scope == 1 ? asset.category == "我的组件" : asset.category != "我的组件")) &&
            (query.isEmpty || asset.name.localizedCaseInsensitiveContains(query) || asset.category.contains(query))
        }
    }

    private func insert(_ kind:ControlKind) {
        guard project.page.layers.count < 64 else { return }
        let layer = PageLayer(control:PanelControl(kind),display:project.display)
        project.page.layers.append(layer)
        inserted(layer.id)
        dismiss()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("组件库").font(.title.bold())
                Text("图层 \(project.page.layers.count) / 64").foregroundStyle(.secondary).monospacedDigit()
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
                                    scope = 1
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
            Text("交互控件").font(.headline)
            HStack(spacing:12) {
                ForEach(ControlKind.allCases,id:\.self) { kind in
                    Button { insert(kind) } label: {
                        VStack(spacing:6) {
                            if let art = try? PanelControl(kind).thumbnail() {
                                Thumb(raster:art).padding(10).frame(maxWidth:.infinity).frame(height:74)
                                    .background(Color(red:0.07,green:0.10,blue:0.16),in:RoundedRectangle(cornerRadius:10))
                            }
                            Label(kind.rawValue,systemImage:"plus.circle").font(.callout)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(project.page.layers.count >= 64)
                }
            }
            Text("在图层属性中设置跳转。生成 STM32 工程时包含按键映射，普通组件与静态导出仅保留初始像素。")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            HStack {
                StudioSearch(prompt: "搜索组件名称或分类", query: $query)
                Picker("来源",selection:$scope) {
                    Text("全部").tag(0)
                    Text("我的组件").tag(1)
                    Text("内置").tag(2)
                }.labelsHidden().pickerStyle(.segmented).frame(width:210)
            }
            if project.page.layers.count >= 64 { Text("图层已满，请先删除一个图层。").foregroundStyle(.orange) }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            let items = matches
            ScrollView {
                if items.isEmpty {
                    Text("没有匹配的组件").foregroundStyle(.secondary).padding()
                    Button("显示全部组件") { scope = 0; query = "" }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 14) {
                    ForEach(items) { asset in
                        Button {
                            do {
                                let id = try project.insertComponent(asset.id)
                                inserted(id)
                                dismiss()
                            } catch { self.error = error.localizedDescription }
                        } label: {
                            VStack(spacing: 5) {
                                LibraryArt(asset:asset).frame(height:72)
                                Text(asset.name).lineLimit(1)
                                Text("\(asset.category) · \(asset.raster.width)×\(asset.raster.height)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }.buttonStyle(.plain).help("插入 " + asset.name).disabled(project.page.layers.count >= 64)
                    }
                }
            }
        }.padding(20).frame(width: 680, height: 580).tint(.pink)
        .onAppear {
            do { preview = try project.page.componentImage(project.assets) }
            catch { self.error = error.localizedDescription }
        }
    }
}
