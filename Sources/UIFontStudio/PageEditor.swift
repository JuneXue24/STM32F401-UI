#if os(macOS)
import SwiftUI
import UIResourceCore

struct PageEditor: View {
    @Binding var project: StudioProject
    @Binding var editing: Bool
    @Binding var compact: Bool
    let export: () -> Void
    let exportAll: () -> Void
    let runtime: () -> Void
    @State private var selectedField = 0
    @State private var guides = true
    @State private var deleting = false
    let png: () -> Void
    let busy: Bool
    let status: String
    @State private var selectedIDs = Set<UUID>()
    @State private var box: CGRect?
    private var selected: Set<UUID> { selectedIDs.intersection(project.page.visibleIDs) }
    private var selection: UUID? {
        get { selectedIDs.count == 1 ? selectedIDs.first : nil }
        nonmutating set { selectedIDs = newValue.map { [$0] } ?? [] }
    }
    @State private var draft: StudioPage?
    @State private var previous: CGPoint?
    @State private var mode = 0
    @State private var zoom = 2
    @State private var brush = 1
    @State private var ink = 9
    @State private var componentsOpen = false
    @State private var search = ""
    @Environment(\.undoManager) private var undoManager
    @State private var snapping = true
    @State private var previewing = false
    @State private var grid = false
    @State private var confirmClear = false

    private var page: StudioPage { draft ?? project.page }
    private var index: Int? { project.page.layers.firstIndex { $0.id == selection } }
    @State private var settings = false
    @State private var dragID: UUID?
    private var panel: UIResourceCore.Display { project.display }
    private var scale: CGFloat { CGFloat(zoom) }
    private var library: [Asset] {
        project.assets.filter {
            if search.isEmpty { return $0.kind != .glyph && $0.kind != .animation }
            return $0.name.localizedCaseInsensitiveContains(search) || $0.category.contains(search)
        }
    }

    var body: some View {
        HStack(spacing:0) {
            sources.frame(width:194)
            Divider()
            VStack(spacing:12) {
                HStack {
                    Picker("",selection:$mode) {
                        Text("移动").tag(0)
                        Text("框选").tag(3)
                        Text("画笔").tag(1)
                        Text("橡皮").tag(2)
                    }.labelsHidden().pickerStyle(.segmented).frame(width:218)
                    Spacer()
                    Toggle("网格",isOn:$grid).toggleStyle(.checkbox).disabled(zoom < 4)
                    Picker("",selection:$zoom) {
                        ForEach([1,2,4,8],id:\.self) { Text("\($0)×").tag($0) }
                    }.labelsHidden().frame(width:72)
                }
                .padding(9).studioSurface()
                HStack {
                    Button { undoManager?.undo() } label: { Image(systemName:"arrow.uturn.backward") }.help("撤销 ⌘Z")
                    Button { undoManager?.redo() } label: { Image(systemName:"arrow.uturn.forward") }.help("重做 ⇧⌘Z")
                    Toggle("吸附",isOn:$snapping).toggleStyle(.checkbox).disabled(mode != 0)
                    Spacer()
                    Button("翻页预览") { previewing = true }.studioAction()
                }.controlSize(.small).disabled(draft != nil)
                GeometryReader { proxy in
                    ScrollView([.horizontal,.vertical]) {
                        artboard.padding(12)
                            .frame(minWidth:proxy.size.width,minHeight:proxy.size.height)
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                    .background(Color.secondary.opacity(0.08),in:RoundedRectangle(cornerRadius:10))
                HStack {
                    Text(panel.label + "  ·  RGB565").monospacedDigit()
                    Spacer()
                    Text(mode == 3 ? "拖框选中相交的可见图层" : mode == 0 ? "拖动选中图层 · 列表可多选" : "只修改顶层手绘像素")
                }.font(.caption).foregroundStyle(.secondary)
            }.padding()
            Divider()
            ScrollView { properties.padding() }.frame(width:264)
        }
        .frame(minWidth:960,minHeight:660)
        .sheet(isPresented:$previewing) {
            ScenePreview(project:project,position:project.sheets.firstIndex { $0.id == project.active } ?? 0)
        }
        .sheet(isPresented: $componentsOpen) {
            ComponentLibrary(project: $project) { id in
                selection = id
                mode = 0
            }
        }
        .sheet(isPresented:$settings) { DisplaySettings(project:$project) }
        .onChange(of:project.display) { _ in
            draft=nil; previous=nil; dragID=nil; box=nil
            zoom = max(panel.width,panel.height) > 240 ? 1 : 2
        }
        .onAppear { selection = project.page.layers.last?.id }
        .onChange(of:project.page.layers.filter(\.visible).map(\.id)) { _ in
            selectedIDs = selected
        }
        .onChange(of:project.active) { _ in
            selection = project.page.layers.last?.id
            box = nil
            dragID = nil
            draft = nil
            previous = nil
            mode = 0
        }
        .confirmationDialog("清空手绘像素？",isPresented:$confirmClear) {
            Button("清空",role:.destructive) { project.page.clearInk() }
        }
    }

    private var pageControls: some View {
        VStack(alignment:.leading,spacing:8) {
            Text("页面  \(project.sheets.count) / 32").font(.headline)
            Picker("当前页面",selection:Binding(get:{project.active},set:{project.selectPage($0)})) {
                ForEach(project.sheets) { sheet in
                    Text("\(sheet.id - StudioPage.pageID + 1) · \(sheet.title)").tag(sheet.id)
                }
            }.labelsHidden()
            TextField("页面名称",text:$project.title)
            Text(String(format:"ID  0x%08X",project.active)).font(.caption.monospaced())
            HStack {
                Button("新建") { project.newPage() }.disabled(project.sheets.count >= 32)
                Button("复制") { project.newPage(copy:true) }.disabled(project.sheets.count >= 32)
                Button(role:.destructive) { deleting = true } label: { Image(systemName:"trash") }
                    .disabled(project.sheets.count == 1)
                    .confirmationDialog("删除当前页面？",isPresented:$deleting) {
                        Button("删除页面",role:.destructive) { project.deletePage() }
                    }
            }.controlSize(.small)
            Menu("套用页面配色") {
                Button("暗夜青绿") { theme(8,9) }
                Button("亮白深蓝") { theme(1,8) }
                Button("黑金") { theme(2,7) }
                Button("黑白") { theme(2,1) }
            }
            Text("配色只改变背景、图标和字形").font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func theme(_ background:Int,_ color:Int) {
        var next = project.page
        next.background = background
        for i in next.layers.indices {
            let source = next.layers[i].source
            if let a = project.assets.first(where:{ $0.id == source }),
               a.kind == .icon || a.kind == .glyph { next.layers[i].tint = color }
        }
        project.page = next
    }

    private var sources: some View {
        VStack(alignment:.leading,spacing:10) {
            Button("返回资源库") { editing = false }.studioAction().keyboardShortcut("[",modifiers:.command)
            Button { settings = true } label: {
                Label(panel.label,systemImage:"display")
            }.keyboardShortcut(",",modifiers:[.command,.shift]).help("屏幕与 Flash 设置")
            pageControls
            Divider()
            Button { componentsOpen = true } label: {
                Label("组件库", systemImage: "square.grid.2x2")
            }.studioAction(primary: true).disabled(draft != nil)
            Text("添加素材").font(.headline)
            StudioSearch(prompt: "名称或分类", query: $search)
            ScrollView {
                LazyVStack(spacing:3) {
                    ForEach(library) { a in
                        Button {
                            let layer = PageLayer(a,display:panel)
                            project.page.layers.append(layer)
                            selection = layer.id
                            mode = 0
                        } label: {
                            HStack {
                                Thumb(raster:a.raster).frame(width:36,height:36).background(.black)
                                Text(a.name).lineLimit(1)
                                Spacer()
                                Image(systemName:"plus")
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain).disabled(project.page.layers.count >= 64)
                    }
                }
            }
            Text("搜索可显示字形和动画帧").font(.caption).foregroundStyle(.secondary)
        }.padding(12)
    }

    @ViewBuilder private var artboard: some View {
        if let r = try? page.render(project.assets) {
            let w = scale*CGFloat(panel.width), h = scale*CGFloat(panel.height)
            Thumb(raster:r).frame(width:w,height:h)
                .overlay(alignment:.topLeading) {
                    if guides {
                        ForEach(0..<4,id:\.self) { i in
                            let field = page.fields[i]
                            if field.enabled {
                                Rectangle()
                                    .strokeBorder(i == selectedField ? Color.orange : Color.cyan,
                                                  style:StrokeStyle(lineWidth:1.5,dash:[4,3]))
                                    .overlay(Text(LiveField.titles[i]).font(.caption2).foregroundStyle(.white)
                                        .background(.black.opacity(0.65)))
                                    .frame(width:CGFloat(field.width)*scale,height:CGFloat(field.height)*scale)
                                    .offset(x:CGFloat(field.x)*scale,y:CGFloat(field.y)*scale)
                            }
                        }
                    }
                    if grid && zoom >= 4 {
                        Path { p in
                            for i in 1..<panel.width {
                                let v = CGFloat(i)*scale
                                p.move(to:CGPoint(x:v,y:0))
                                p.addLine(to:CGPoint(x:v,y:h))
                            }
                            for i in 1..<panel.height {
                                let v = CGFloat(i)*scale
                                p.move(to:CGPoint(x:0,y:v))
                                p.addLine(to:CGPoint(x:w,y:v))
                            }
                        }.stroke(.white.opacity(0.24),lineWidth:0.5)
                    }
                    if mode == 0 || mode == 3 {
                        ForEach(page.layers.filter { $0.visible && selectedIDs.contains($0.id) }) { l in
                            Rectangle().strokeBorder(Color.accentColor,lineWidth:1.5)
                                .frame(width:CGFloat(l.width)*scale,height:CGFloat(l.height)*scale)
                                .offset(x:CGFloat(l.x)*scale,y:CGFloat(l.y)*scale)
                        }
                    }
                    if let box {
                        Rectangle().fill(Color.accentColor.opacity(0.16))
                            .overlay(Rectangle().strokeBorder(Color.accentColor,style:StrokeStyle(dash:[5,3])))
                            .frame(width:box.width,height:box.height)
                            .offset(x:box.minX,y:box.minY)
                    }
                }.clipped().contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:0).onChanged(update).onEnded { value in
                    update(value)
                    if let box {
                        selectedIDs = project.page.layersInBox(x1:box.minX/scale, y1:box.minY/scale, x2:box.maxX/scale, y2:box.maxY/scale)
                        self.box = nil
                        mode = 0
                    } else if let draft {
                        commit(draft)
                    }
                    draft = nil
                    previous = nil
                    dragID = nil
                })
        } else { Text("无法合成页面，请检查图层") }
    }

    private func update(_ value: DragGesture.Value) {
        if mode == 3 {
            box = CGRect(origin:value.startLocation,size:value.translation).standardized
            return
        }
        var next = draft ?? project.page
        if mode == 0 {
            if dragID == nil {
                let px = Int(value.startLocation.x/scale), py = Int(value.startLocation.y/scale)
                if let hit = next.layers.last(where: { l in
                    guard l.visible,px>=l.x,px<l.x+l.width,py>=l.y,py<l.y+l.height,
                          let a=project.assets.first(where:{ $0.id==l.source }) else { return false }
                    return a.raster.pixel((px-l.x)*a.raster.width/l.width,
                                          (py-l.y)*a.raster.height/l.height).a > 0
                }) {
                    dragID = hit.id
                    if !selected.contains(hit.id) { selection = hit.id }
                } else { selection = nil; return }
            }
            if selected.count > 1 {
                let dx = Int((value.translation.width/scale).rounded())
                let dy = Int((value.translation.height/scale).rounded())
                draft = project.page.arranged(selected, .move(dx, dy, snap: snapping))
                return
            }
            guard let i = next.layers.firstIndex(where: { $0.id==dragID }) else { return }
            let origin = project.page.layers[i]
            let x = origin.x + Int((value.translation.width/scale).rounded())
            let y = origin.y + Int((value.translation.height/scale).rounded())
            next.layers[i].move(toX:x,y:y,display:panel)
            if snapping && (x != origin.x || y != origin.y) {
                next.layers[i].snap(on:panel,near:project.page.layers)
            }
        } else {
            func point(_ p:CGPoint) -> (Int,Int) {
                (max(0,min(panel.width-1,Int(p.x/scale))),max(0,min(panel.height-1,Int(p.y/scale))))
            }
            next.showInk = true
            next.stroke(from:point(previous ?? value.startLocation),to:point(value.location),
                        color:mode == 1 ? ink : 0,size:brush)
            previous = value.location
        }
        draft = next
    }

    private func palette(_ title:String, _ value:Binding<Int>, original:Bool = false) -> some View {
        VStack(alignment:.leading) {
            Text(title).font(.caption)
            HStack(spacing:4) {
                ForEach((original ? 0 : 1)..<10,id:\.self) { i in
                    let c = StudioPage.colors[i]
                    Button { value.wrappedValue = i } label: {
                        ZStack {
                            Circle().fill(Color(red:Double(c.r)/255,green:Double(c.g)/255,blue:Double(c.b)/255))
                            if i == 0 { Text("原").font(.caption2).foregroundStyle(.white) }
                        }.frame(width:18,height:18)
                            .overlay(Circle().stroke(value.wrappedValue == i ? Color.accentColor : Color.gray,
                                                     lineWidth:value.wrappedValue == i ? 3 : 0.5))
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    private var properties: some View {
        VStack(alignment:.leading,spacing:12) {
            Text("图层  \(project.page.layers.count) / 64").font(.headline)
            Toggle("手绘层",isOn:$project.page.showInk)
            Stepper("笔宽  \(brush) px",value:$brush,in:1...15,step:2)
            palette("画笔",$ink)
            Button("清空手绘") { confirmClear = true }
            Divider()
            selectionTools
            if let i = index { controls(i) }
            if project.page.layers.isEmpty {
                Text("在左侧点选素材，再拖动调整位置。").font(.caption).foregroundStyle(.secondary)
            }
            ScrollView {
                VStack(spacing:1) {
            ForEach(Array(project.page.layers.reversed())) { layer in
                HStack {
                    Button {
                        if let i = project.page.layers.firstIndex(where:{ $0.id == layer.id }) {
                            project.page.layers[i].visible.toggle()
                        }
                    } label: { Image(systemName:layer.visible ? "eye" : "eye.slash") }
                    Button {
                        if selected.contains(layer.id) { selectedIDs.remove(layer.id) }
                        else { selectedIDs = selected.union([layer.id]) }
                        mode = 0
                    } label: {
                        Image(systemName: selected.contains(layer.id) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selected.contains(layer.id) ? Color.accentColor : Color.secondary)
                    }.disabled(!layer.visible).help("切换多选")
                    Button {
                        selection = layer.id
                        mode = 0
                    } label: {
                        Text(project.assets.first(where: { $0.id == layer.source })?.name ?? "缺少素材")
                            .frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    }
                }.buttonStyle(.plain).padding(5)
                    .background(selectedIDs.contains(layer.id) ? Color.accentColor.opacity(0.18) : Color.clear,
                                in:RoundedRectangle(cornerRadius:5))
                .contextMenu {
                    Button("复制图层") { duplicate(layer) }.disabled(project.page.layers.count>=64)
                    Button(layer.visible ? "隐藏图层" : "显示图层") {
                        if let j=project.page.layers.firstIndex(where:{ $0.id==layer.id }) {
                            project.page.layers[j].visible.toggle()
                        }
                    }
                    Button("删除图层",role:.destructive) { remove(layer) }
                }
            }
                }
            }.frame(height:min(145,CGFloat(project.page.layers.count)*31))
            palette("背景",$project.page.background)
            Divider()
            fieldPanel
            Divider()
            Toggle("UIF2 无损压缩",isOn:$compact)
            Button("导出当前页",action:export)
                .studioAction(primary: true).disabled(busy || project.partition == 0 || (!compact && project.partition < project.singleBytes))
            Button("导出全部页面 · 原始 \(project.pageBytes.formatted()) B",action:exportAll)
                .disabled(busy || project.partition == 0 || (!compact && project.partition < project.pageBytes))
            if !compact && project.partition < project.pageBytes {
                Text("全部页面超出分区容量").foregroundStyle(.red)
            }
            Button("另存为 PNG",action:png)
            Text("未压缩单页 \(project.singleBytes.formatted()) B · 基址 0x" + project.baseHex).font(.caption)
            if !compact && project.partition < project.singleBytes { Text("请回资源库调整 Flash 地址").foregroundStyle(.red) }
            if busy { ProgressView() }
            Text(status).font(.caption).textSelection(.enabled)
        }
    }

    private var fieldPanel: some View {
        let slot = selectedField
        let field = project.page.fields[slot]
        let value = Binding<LiveField>(get:{ project.page.fields[slot] },set:{ update in
            var adjusted = update
            adjusted.x = min(adjusted.x,panel.width-adjusted.width)
            adjusted.y = min(adjusted.y,panel.height-adjusted.height)
            project.page.fields[slot] = adjusted
        })
        return VStack(alignment:.leading,spacing:9) {
            Text("STM32 动态字段").font(.headline)
            Picker("字段",selection:$selectedField) {
                ForEach(0..<4,id:\.self) { i in Text(LiveField.titles[i]).tag(i) }
            }
            Toggle("在当前页面启用",isOn:value.enabled)
            if field.enabled {
                HStack {
                    Stepper("X \(field.x)",value:value.x,in:0...(panel.width-field.width))
                    Stepper("Y \(field.y)",value:value.y,in:0...(panel.height-field.height))
                }
                HStack {
                    Stepper("宽 \(field.width)",value:value.width,in:1...panel.width)
                    Stepper("高 \(field.height)",value:value.height,in:1...panel.height)
                }
                palette("文字颜色",value.color)
                Text("内置汉字高 24 px，数字高 14 px。文字放不下时固件返回错误。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Toggle("显示字段边界",isOn:$guides)
            Button("生成 STM32 工程文件",action:runtime)
                .studioAction(primary: true).disabled(busy || project.partition == 0)
            Text("包含所有页面、字形和 C99 运行时。下方静态导出不含动态字段。")
                .font(.caption).foregroundStyle(.secondary)
        }.controlSize(.small)
    }

    private func commit(_ next: StudioPage) {
        let old = project.page
        if mode == 0 && old.layers.elementsEqual(next.layers, by: { $0.x == $1.x && $0.y == $1.y }) { return }
        project.page = next
    }

    private func layoutButton(_ title: String, _ layout: GroupLayout) -> some View {
        let available = project.page.arranged(selected, layout) != nil
        return Button(title) {
            if let next = project.page.arranged(selected, layout) { commit(next) }
        }.disabled(!available).help(available ? title : "请检查选区空间和图层可见范围")
    }

    private var selectionTools: some View {
        VStack(alignment:.leading, spacing:8) {
            HStack {
                Text("已选 \(selected.count)").monospacedDigit()
                Spacer()
                Button("全选") { selectedIDs = project.page.visibleIDs; mode = 0 }
                    .disabled(project.page.visibleIDs.isEmpty)
                Button("取消") { selection = nil }.disabled(selectedIDs.isEmpty)
            }
            if selected.count > 1 {
                Menu("对齐到选区") {
                    ForEach(LayerPlacement.allCases, id:\.rawValue) { edge in
                        layoutButton(edge.rawValue, .align(edge))
                    }
                }
                HStack {
                    layoutButton("水平等距", .distribute(horizontal:true))
                    layoutButton("垂直等距", .distribute(horizontal:false))
                }
                Text("等距需要至少三个图层和足够空间。").foregroundStyle(.secondary)
            }
        }.controlSize(.small).font(.caption).disabled(draft != nil || box != nil)
    }

    private func controls(_ i:Int) -> some View {
        let l = page.layers[i]
        // Bind by persistent identity so undo or deletion cannot redirect a stale control.
        let binding = Binding<PageLayer>(get:{
            project.page.layers.first(where:{ $0.id == l.id }) ?? l
        },set:{ updated in
            guard let j = project.page.layers.firstIndex(where:{ $0.id == l.id }) else { return }
            var adjusted = updated
            adjusted.move(toX:updated.x,y:updated.y,display:panel)
            project.page.layers[j] = adjusted
        })
        return VStack(alignment:.leading,spacing:8) {
            HStack {
                Stepper("X \(l.x)",value:binding.x,in:(1-l.width)...(panel.width-1))
                Stepper("Y \(l.y)",value:binding.y,in:(1-l.height)...(panel.height-1))
            }
            HStack {
                Stepper("宽 \(l.width)",value:binding.width,in:1...panel.width)
                Stepper("高 \(l.height)",value:binding.height,in:1...panel.height)
            }
            Menu("对齐到画布") {
                ForEach(LayerPlacement.allCases,id:\.rawValue) { edge in
                    Button(edge.rawValue) {
                        var aligned = l
                        aligned.align(edge,on:panel)
                        binding.wrappedValue = aligned
                    }
                }
            }
            palette("图层着色",binding.tint,original:true)
            Button("复制图层") { duplicate(l) }.keyboardShortcut("d",modifiers:.command)
                .disabled(project.page.layers.count>=64)
            HStack {
                Button("上移") { reorder(1) }.disabled(i+1 == project.page.layers.count)
                Button("下移") { reorder(-1) }.disabled(i == 0)
                Button("居中") {
                    var centered = l
                    centered.move(toX:(panel.width-l.width)/2,y:(panel.height-l.height)/2,display:panel)
                    binding.wrappedValue = centered
                }
                Button(role:.destructive) {
                    remove(l)
                } label: { Image(systemName:"trash") }
            }
        }.font(.caption)
    }

    private func duplicate(_ layer:PageLayer) {
        guard project.page.layers.count<64 else { return }
        var copy=layer
        copy.id=UUID()
        copy.move(toX:layer.x+4,y:layer.y+4,display:panel)
        project.page.layers.append(copy)
        selection=copy.id
        mode=0
    }

    private func remove(_ l:PageLayer) {
        project.page.layers.removeAll { $0.id==l.id }
        if selection==l.id { selection=project.page.layers.last?.id }
    }

    private func reorder(_ delta:Int) {
        guard let i = index, project.page.layers.indices.contains(i+delta) else { return }
        project.page.layers.swapAt(i,i+delta)
    }
}
#endif
