#if os(macOS)
import SwiftUI
import UIResourceCore

struct PageManager: View {
    @Binding private var project: StudioProject
    @State private var draft: StudioProject
    @State private var tab: Int
    @State private var query = ""
    @State private var deleting = false
    @State private var prefix = UUID().uuidString + "/"
    @Environment(\.dismiss) private var dismiss

    init(project: Binding<StudioProject>, tab: Int = 0) {
        _project = project
        _draft = State(initialValue:project.wrappedValue)
        _tab = State(initialValue:tab)
    }

    private func title(_ id: UInt32) -> String {
        guard let i = draft.sheets.firstIndex(where:{ $0.id == id }) else { return "未设置" }
        let name = draft.sheets[i].title
        return "\(i+1) · " + (name.isEmpty ? "未命名" : name)
    }

    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text("页面管理").font(.title.bold())
                Text("\(draft.sheets.count) / 32").monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                Picker("视图",selection:$tab) {
                    Text("页面").tag(0)
                    Text("跳转关系").tag(1)
                    Text("模板").tag(2)
                }.labelsHidden().pickerStyle(.segmented).frame(width:240)
            }
            Divider()
            if tab == 0 { pages }
            else if tab == 1 { routes }
            else { templates }
            Divider()
            HStack {
                Text("编辑页  " + title(draft.active)).lineLimit(1)
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("应用并编辑") { project = draft; dismiss() }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }.padding(20).frame(width:780,height:548).tint(.pink)
    }

    private var pages: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Button("新建空白页") { draft.newPage() }.disabled(!draft.canCreatePage)
                Button("复制当前页") { draft.newPage(copy:true) }.disabled(!draft.canCreatePage)
                Button("设为首页") {
                    draft.movePage(draft.active,onto:draft.sheets[0].id)
                }.disabled(draft.active == draft.sheets[0].id)
                Spacer()
                Button(role:.destructive) { deleting = true } label: { Label("删除",systemImage:"trash") }
                    .disabled(draft.sheets.count == 1)
                    .confirmationDialog("删除当前页？",isPresented:$deleting) {
                        Button("删除页面",role:.destructive) { draft.deletePage() }
                    } message: {
                        let count = draft.pageRoutes.filter { $0.source != draft.active && $0.target == draft.active }.count
                        Text("其他页面中指向该页的 \(count) 个跳转将被清除。")
                    }
            }
            Text("拖动缩略图调整顺序。第 1 页是 STM32 运行时首页，排序保留原有页面 ID。")
                .font(.callout).foregroundStyle(.secondary)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:14),count:4),spacing:16) {
                        ForEach(draft.sheets) { sheet in
                            card(sheet).id(sheet.id)
                        }
                    }.padding(.vertical,4)
                }.onChange(of:draft.active) { _, id in reader.scrollTo(id,anchor:.center) }
                .onAppear { reader.scrollTo(draft.active,anchor:.center) }
            }
            HStack {
                Text("页面名称")
                TextField("未命名",text:$draft.title)
                Text(String(format:"ID 0x%08X",draft.active)).font(.caption.monospaced()).foregroundStyle(.secondary)
            }
        }
    }

    private func card(_ sheet:StudioProject.Sheet) -> some View {
        let id = sheet.id
        let selected = draft.active == id
        let i = draft.sheets.firstIndex(where:{ $0.id == id }) ?? 0
        return VStack(alignment:.leading,spacing:7) {
            PageArt(sheet:sheet,assets:draft.assets).frame(height:134)
                .overlay(RoundedRectangle(cornerRadius:10).strokeBorder(selected ? Color.pink : .clear,lineWidth:3))
                .draggable(prefix + String(id))
                .dropDestination(for:String.self) { values,_ in
                    guard values.count == 1,let value = values.first,value.hasPrefix(prefix),
                          let source = UInt32(value.dropFirst(prefix.count)) else { return false }
                    return draft.movePage(source,onto:id)
                }
            HStack(spacing:4) {
                if i == 0 { Image(systemName:"house.fill").foregroundStyle(.pink).help("运行时首页") }
                Text(title(id)).font(.headline).lineLimit(1)
                Spacer()
                if selected { Image(systemName:"checkmark.circle.fill").foregroundStyle(.pink) }
            }
            Text("\(sheet.content.layers.count) 个图层 · " + String(format:"0x%08X",id))
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }.contentShape(Rectangle()).onTapGesture { draft.selectPage(id) }
        .contextMenu {
            Button("前移") { if i > 0 { draft.movePage(id,onto:draft.sheets[i-1].id) } }.disabled(i == 0)
            Button("后移") { if i+1 < draft.sheets.count { draft.movePage(id,onto:draft.sheets[i+1].id) } }
                .disabled(i+1 >= draft.sheets.count)
            Button("查看跳转") { draft.selectPage(id); tab = 1 }
        }
    }

    private var routes: some View {
        let links = draft.pageRoutes
        let missing = links.filter { $0.target == nil }.count
        return VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("控件跳转").font(.title3.bold())
                Spacer()
                Text("\(links.count) 个控件 · \(missing) 个未设置").foregroundStyle(missing > 0 ? Color.orange : Color.secondary)
            }
            Text("隐藏控件不生成按键映射。STM32 键盘跳转需要业务层验证，锁定控件需先解锁才能编辑。")
                .foregroundStyle(.secondary).font(.callout)
            if links.isEmpty {
                VStack(spacing:10) {
                    Image(systemName:"arrow.triangle.branch").font(.largeTitle)
                    Text("在组件库插入数字键盘或跳转按钮后，可在这里设置目标页。")
                }.frame(maxWidth:.infinity,maxHeight:.infinity).foregroundStyle(.secondary)
            } else {
                ScrollView {
                    LazyVStack(spacing:12) {
                        ForEach(links) { route in routeRow(route) }
                    }
                }
            }
        }
    }

    private func routeRow(_ route:PageRoute) -> some View {
        HStack(spacing:10) {
            node(route.source)
            VStack(spacing:5) {
                Text(route.caption).lineLimit(1).font(.headline)
                HStack(spacing:0) {
                    Rectangle().frame(height:1)
                    Image(systemName:"arrowtriangle.right.fill").font(.caption2)
                }.foregroundStyle(route.target == nil ? Color.orange : Color.pink)
                HStack {
                    if route.layer.isLocked { Image(systemName:"lock.fill") }
                    if !route.layer.visible { Image(systemName:"eye.slash") }
                    Text(route.layer.control?.kind == .keypad ? "满 6 位" : "点击")
                }.font(.caption).foregroundStyle(.secondary)
            }.frame(width:106)
            if let id = route.target { node(id) }
            else { Text("未连接").foregroundStyle(.orange).frame(width:186) }
            Spacer()
            Picker("目标",selection:Binding<UInt32?>(get:{ route.target },set:{ _ = draft.setRoute(route,to:$0) })) {
                Text("未设置").tag(nil as UInt32?)
                ForEach(draft.sheets) { sheet in Text(title(sheet.id)).tag(Optional(sheet.id)) }
            }.labelsHidden().frame(width:154).disabled(route.layer.isLocked)
        }.padding(12).background(Color.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:12))
    }

    @ViewBuilder private func node(_ id:UInt32) -> some View {
        if let sheet = draft.sheets.first(where:{ $0.id == id }) {
            Button { draft.selectPage(id); tab = 0 } label: {
                HStack {
                    PageArt(sheet:sheet,assets:draft.assets).id(id).frame(width:62,height:62)
                    Text(title(id)).lineLimit(2)
                }.frame(width:186,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain).help("定位页面")
        }
    }

    private var templates: some View {
        let items = draft.assets.filter { $0.kind == .screen &&
            (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.libraryTitle.localizedCaseInsensitiveContains(query)) }
        return VStack(alignment:.leading,spacing:10) {
            StudioSearch(prompt:"搜索内置整屏模板",query:$query)
            Text(draft.canCreatePage ? "点选模板新建独立页面。模板为静态图片，将按屏幕短边等比居中。" : "页面已满，请先删除页面。")
                .foregroundStyle(.secondary)
            ScrollView {
                if items.isEmpty { Button("没有匹配结果 · 清空搜索") { query = "" } }
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:14),count:5),spacing:16) {
                    ForEach(items) { asset in
                        Button {
                            if draft.createFromTemplate(asset.id) { tab = 0 }
                        } label: {
                            VStack {
                                LibraryArt(asset:asset).aspectRatio(1,contentMode:.fit)
                                Text(asset.libraryTitle).lineLimit(1)
                            }
                        }.buttonStyle(.plain).disabled(!draft.canCreatePage)
                    }
                }
            }
        }
    }
}

private struct PageArt: View {
    let sheet: StudioProject.Sheet
    let assets: [Asset]
    @State private var raster: Raster?
    @State private var failed = false
    var body: some View {
        ZStack {
            Color(white:0.075)
            if let raster { Thumb(raster:raster) }
            else if failed { Text("无法预览").foregroundStyle(.white) }
            else { ProgressView().controlSize(.small) }
        }.clipShape(RoundedRectangle(cornerRadius:10))
        .task(id:sheet.id) {
            let page = sheet.content, library = assets
            let image = await Task.detached(priority:.userInitiated) { try? page.render(library) }.value
            guard !Task.isCancelled else { return }
            failed = image == nil
            raster = image
        }
    }
}
#endif
