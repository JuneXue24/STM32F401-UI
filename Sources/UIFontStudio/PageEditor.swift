#if os(macOS)
import SwiftUI
import AppKit
import UIResourceCore

struct PageEditor: View {
    @Binding var project: StudioProject
    @Binding var editing: Bool
    @Binding var compact: Bool
    let export: () -> Void
    let exportAll: () -> Void
    let runtime: (PreviewValues) -> Void
    @State private var showingTheme = false
    private enum ReviewMode: Int, Identifiable {
        case manual, export
        var id: Int { rawValue }
    }
    @State private var reviewingFields: ReviewMode?
    @State private var exportAfterReview = false
    @State private var testingBoard = false
    @State private var selectedField = 0
    @State private var guides = true
    @State private var editFields = false
    @State private var fieldDrag: FieldDrag?
    private var positioning: Bool { showProperties && section == 2 && editFields }
    @State private var liveSamples = true
    @State private var sampleInputs = PreviewValues()
    private var samples: PreviewValues { project.previewValues(sampleInputs) }
    private var sampleBinding: Binding<PreviewValues> {
        Binding(get:{ samples },set:{ sampleInputs = $0 })
    }
    private var sampling: Bool { showProperties && section == 2 && liveSamples }
    @State private var deleting = false
    let png: () -> Void
    let busy: Bool
    let status: String
    @FocusState private var canvasFocused: Bool
    @State private var renameID: UUID?
    @State private var nameDraft = ""
    @State private var selectedIDs = Set<UUID>()
    @State private var box: CGRect?
    private var selected: Set<UUID> { project.page.expanded(selectedIDs) }
    private var selection: UUID? {
        get { selected.count == 1 ? selected.first : nil }
        nonmutating set { selectedIDs = newValue.map { project.page.expanded([$0]) } ?? [] }
    }
    @State private var draft: StudioPage?
    @State private var previous: CGPoint?
    @State private var textRequest: PageLayer?
    @State private var section = 0
    @State private var layerSearch = ""
    @State private var layerFilter = LayerFilter.all
    @State private var showSources = true
    @State private var showProperties = true
    @State private var mode = 0
    @State private var copiedPaint: UIResourceCore.ShapeStyle?
    @State private var shape = UIResourceCore.ShapeStyle(.rounded)
    @State private var sampled = false
    @State private var camera = CanvasCamera()
    @State private var referenceLines = CanvasGuides()
    @State private var brush = 1
    @State private var ink = 9
    @State private var managing = false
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
    private var scale: CGFloat { camera.zoom }
    private var library: [Asset] {
        project.assets.filter {
            if search.isEmpty { return $0.kind != .glyph && $0.kind != .animation }
            return $0.libraryTitle.localizedCaseInsensitiveContains(search) || $0.name.localizedCaseInsensitiveContains(search) || $0.category.contains(search)
        }
    }

    var body: some View {
        let rendered = try? page.preview(project.assets, values:sampling ? samples : nil, checkContrast:sampling)
        HStack(spacing:0) {
            if showSources {
                sources.frame(width:204).background(.bar)
                Divider()
            }
            VStack(spacing:12) {
                CanvasTools(mode:$mode,shape:$shape,ink:ink).disabled(draft != nil || box != nil)
                HStack {
                    Button { undoManager?.undo() } label: { Image(systemName:"arrow.uturn.backward") }.help("撤销 ⌘Z")
                    Button { undoManager?.redo() } label: { Image(systemName:"arrow.uturn.forward") }.help("重做 ⇧⌘Z")
                    Toggle("网格",isOn:$grid).toggleStyle(.checkbox).disabled(scale < 4).help("放大到 400% 后可用")
                    Toggle("吸附",isOn:$snapping).toggleStyle(.checkbox).disabled(mode != 0 && !positioning)
                    Spacer()
                    Text("图层 \(page.layers.count) / 64").foregroundStyle(.secondary).monospacedDigit()
                }.controlSize(.small).disabled(draft != nil)
                CanvasWorkspace(panel: panel, camera: $camera, guides: $referenceLines,
                                metrics: dragMetrics, snapping: snapping,
                                busy: reviewingFields != nil || fieldDrag != nil || showingTheme || managing || textRequest != nil || draft != nil || box != nil || previewing || settings || componentsOpen,
                                content: artboard(rendered?.image))
                HStack {
                    Text(panel.label + "  ·  RGB565").monospacedDigit()
                    Spacer()
                    Text(toolHint).lineLimit(1)
                }.font(.caption).foregroundStyle(.secondary)
            }.padding()
            if showProperties {
                Divider()
                VStack(spacing:0) {
                    Picker("属性面板",selection:$section) {
                        Text("图层").tag(0)
                        Text("画布").tag(1)
                        Text("导出").tag(2)
                    }.pickerStyle(.segmented).labelsHidden().padding(12)
                    Divider()
                    ScrollView { properties(rendered?.warnings ?? ["画布渲染失败"]).padding(12) }.id(section)
                }.frame(width:286).background(Color(nsColor:.windowBackgroundColor))
            }
        }
        .frame(minWidth:960,minHeight:660)
        .tint(.pink)
        .toolbar {
            ToolbarItemGroup(placement:.navigation) {
                Button { editing = false } label: { Label("资源库",systemImage:"chevron.left") }
                    .keyboardShortcut("[",modifiers:.command).help("返回资源库")
                Button { showSources.toggle() } label: { Label("素材",systemImage:"sidebar.left") }
                    .help("显示或隐藏素材栏")
            }
            ToolbarItem(placement:.principal) {
                Text(project.title).font(.headline).lineLimit(1).frame(maxWidth:220)
            }
            ToolbarItemGroup(placement:.primaryAction) {
                Button { managing = true } label: { Label("页面管理",systemImage:"rectangle.stack") }
                    .keyboardShortcut("g",modifiers:[.command,.shift]).help("页面管理")
                Button { showingTheme = true } label: { Label("主题",systemImage:"paintpalette") }
                    .help("主题与组件外观").disabled(busy || draft != nil || box != nil)
                Button { componentsOpen = true } label: { Label("组件库",systemImage:"square.grid.2x2") }
                Button { previewing = true } label: { Label("翻页预览",systemImage:"play.fill") }
                    .keyboardShortcut("p",modifiers:[.command,.shift]).help("翻页预览")
                Button { showProperties.toggle() } label: { Label("属性",systemImage:"sidebar.right") }
                    .keyboardShortcut("i",modifiers:[.command,.option]).help("显示或隐藏图层属性")
            }
        }
        .sheet(item:$textRequest) { layer in
            TextComposer(project:project,layer:layer) { updated,id in
                project = updated
                selectedIDs = [id]
                mode = 0
            }
        }
        .sheet(item:$reviewingFields,onDismiss:{
            let proceed = exportAfterReview
            exportAfterReview = false
            if proceed { runtime(samples) }
        }) { review in
            FieldAuditView(project:$project,values:samples,exportReview:review == .export,
                           proceed:{ exportAfterReview = true }) { id, slot in
                if project.active != id { project.selectPage(id) }
                selectedField = slot
                liveSamples = true
                section = 2
                editFields = true
                mode = 0
            }
        }
        .sheet(isPresented:$showingTheme) { ThemeStudio(project:$project) }
        .sheet(isPresented:$testingBoard) { BoardStudio(project:$project) }
        .sheet(isPresented:$managing) {
            PageManager(project:$project)
        }
        .sheet(isPresented:$previewing) {
            ScenePreview(project:project,position:project.sheets.firstIndex { $0.id == project.active } ?? 0)
        }
        .sheet(isPresented: $componentsOpen) {
            ComponentLibrary(project: $project) { id in
                selection = id
                section = 0
                mode = 0
            }
        }
        .sheet(isPresented:$settings) { DisplaySettings(project:$project) }
        .onChange(of:project.display) {
            draft=nil; previous=nil; dragID=nil; box=nil; fieldDrag=nil
            referenceLines = CanvasGuides()
        }
        .onAppear { selection = project.page.layers.last(where: { $0.editable })?.id }
        .onChange(of:project.page.editableIDs) {
            selectedIDs = selected
        }
        .onChange(of:positioning) { _, active in
            if !active {
                if fieldDrag != nil { draft = nil; fieldDrag = nil }
                editFields = false
            }
        }
        .onChange(of:mode) { _, tool in
            if positioning && tool == 0 { return }
            editFields = false
            if tool == 4 || [1,2,5,6].contains(tool) {
                section = 1
                showProperties = true
            } else if tool == 0 || tool == 3 { section = 0 }
        }
        .onChange(of:project.active) {
            fieldDrag = nil
            layerFilter = .all
            layerSearch = ""
            selection = project.page.layers.last(where: { $0.editable })?.id
            box = nil
            dragID = nil
            draft = nil
            previous = nil
            mode = 0
        }
        .alert("图层名称", isPresented: Binding(get: { renameID != nil }, set: { if !$0 { renameID = nil } })) {
            TextField("留空恢复素材名称", text: $nameDraft)
            Button("取消", role: .cancel) { renameID = nil }
            Button("确定") {
                if let i = project.page.layers.firstIndex(where: { $0.id == renameID && !$0.isLocked }) {
                    let name = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    project.page.layers[i].label = name.isEmpty ? nil : name
                }
                renameID = nil
            }.disabled(nameDraft.count > 48)
        }
        .confirmationDialog("清空手绘像素？",isPresented:$confirmClear) {
            Button("清空",role:.destructive) { project.page.clearInk() }
        }
    }

    private var pageControls: some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Text("页面  \(project.sheets.count) / 32").font(.headline)
                Spacer()
                Button("管理") { managing = true }.buttonStyle(.link)
            }
            Picker("当前页面",selection:Binding(get:{project.active},set:{project.selectPage($0)})) {
                ForEach(Array(project.sheets.enumerated()),id:\.element.id) { index,sheet in
                    Text("\(index+1) · \(sheet.title)").tag(sheet.id)
                }
            }.labelsHidden()
            TextField("页面名称",text:$project.title)
            Text(String(format:"ID  0x%08X",project.active)).font(.caption.monospaced())
            HStack {
                Button("新建") { project.newPage() }.disabled(!project.canCreatePage)
                Button("复制") { project.newPage(copy:true) }.disabled(!project.canCreatePage)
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
        for i in next.layers.indices where !next.layers[i].isLocked {
            let source = next.layers[i].source
            if let a = project.assets.first(where:{ $0.id == source }),
               a.kind == .icon || a.kind == .glyph { next.layers[i].tint = color }
        }
        project.page = next
    }

    private var sources: some View {
        VStack(alignment:.leading,spacing:10) {
            Button { settings = true } label: {
                Label(panel.label,systemImage:"display")
            }.keyboardShortcut(",",modifiers:[.command,.shift]).help("屏幕与 Flash 设置")
            pageControls
            Divider()
            Button { componentsOpen = true } label: {
                Label("组件库", systemImage: "square.grid.2x2")
            }.buttonStyle(.borderedProminent).disabled(draft != nil)
            Text("添加素材").font(.headline)
            StudioSearch(prompt: "名称或分类", query: $search)
            ScrollView {
                LazyVStack(spacing:3) {
                    ForEach(library) { a in
                        Button {
                            let layer = PageLayer(a,display:panel)
                            project.page.layers.append(layer)
                            selection = layer.id
                            section = 0
                            mode = 0
                        } label: {
                            HStack {
                                LibraryArt(asset:a).frame(width:36,height:36)
                                Text(a.libraryTitle).lineLimit(1)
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

    private var toolHint: String {
        if positioning { return "拖动字段 · 右下角缩放 · 方向键微调 · ⇧ 加速" }
        switch mode {
        case 0: return "拖动选中图层 · 列表可多选"
        case 3: return "拖框选中相交的可见图层"
        case 7: return project.page.layers.count >= 64 ? "图层已满" : "单击输入文字，或拖出文本框"
        case 4: return project.page.layers.count >= 64 ? "图层已满，请先删除图层" : "拖动创建" + shape.kind.rawValue
        case 5: return "仅填充手绘层的连通区域"
        case 6: return "取合成画面最接近的调色板颜色"
        default: return "只修改顶层手绘像素"
        }
    }

    private var dragMetrics: DragMetrics? {
        guard let draft, mode == 0, dragID != nil else { return nil }
        return DragMetrics(original:project.page,current:draft,ids:selected,guides:referenceLines)
    }

    @ViewBuilder private func artboard(_ raster: Raster?) -> some View {
        if let r = raster {
            let w = scale*CGFloat(panel.width), h = scale*CGFloat(panel.height)
            Thumb(raster:r).frame(width:w,height:h)
                .overlay(alignment:.topLeading) {
                    ZStack(alignment:.topLeading) {
                        if guides || positioning {
                            ForEach(0..<4,id:\.self) { i in
                                let field = page.fields[i]
                                if field.enabled {
                                    Rectangle()
                                        .strokeBorder(i == selectedField ? Color.orange : Color.cyan,
                                                      style:StrokeStyle(lineWidth:1.5,dash:[4,3]))
                                        .overlay {
                                            if !sampling {
                                                Text(LiveField.titles[i]).font(.caption2).foregroundStyle(.white)
                                                    .background(.black.opacity(0.65))
                                            }
                                        }
                                        .frame(width:CGFloat(field.width)*scale,height:CGFloat(field.height)*scale)
                                        .overlay(alignment:.bottomTrailing) {
                                            if positioning && selectedField == i {
                                                let size = min(12,CGFloat(min(field.width,field.height))*scale/2)
                                                RoundedRectangle(cornerRadius:2).fill(.orange)
                                                    .frame(width:size,height:size)
                                            }
                                        }
                                        .offset(x:CGFloat(field.x)*scale,y:CGFloat(field.y)*scale)
                                }
                            }
                        }
                        if grid && scale >= 4 {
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
                        if !positioning && (mode == 0 || mode == 3) {
                            ForEach(page.layers.filter { $0.visible && selected.contains($0.id) }) { l in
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
                    }.frame(width:w,height:h,alignment:.topLeading)
                }.clipped().contentShape(Rectangle())
                .focusable()
                .focused($canvasFocused)
                .onMoveCommand(perform: nudge)
                .gesture(DragGesture(minimumDistance:0).onChanged(update).onEnded { value in
                    guard !positioning else { return }
                    if mode == 7 {
                        guard page.layers.count < 64 else { return }
                        let a = value.startLocation, b = value.location
                        let drag = abs(a.x-b.x) >= 4*scale && abs(a.y-b.y) >= 4*scale
                        let x = max(0,min(panel.width-1,Int((drag ? min(a.x,b.x) : a.x)/scale)))
                        let y = max(0,min(panel.height-1,Int((drag ? min(a.y,b.y) : a.y)/scale)))
                        let w = drag ? Int(abs(a.x-b.x)/scale)+1 : panel.width
                        let h = drag ? Int(abs(a.y-b.y)/scale)+1 : 24
                        textRequest = PageLayer(text:LayerText(""),x:x,y:y,width:min(panel.width-x,w),height:min(panel.height-y,h))
                        return
                    }
                    update(value)
                    if let box {
                        selectedIDs = project.page.layersInBox(x1:box.minX/scale, y1:box.minY/scale, x2:box.maxX/scale, y2:box.maxY/scale)
                        self.box = nil
                        mode = 0
                    } else if let draft {
                        commit(draft)
                        if mode == 4 {
                            selectedIDs = Set(draft.layers.suffix(1).map(\.id))
                            mode = 0
                        }
                    }
                    if sampled { sampled = false; mode = 1 }
                    draft = nil
                    previous = nil
                    dragID = nil
                }, including:positioning ? .none : .all)
                .overlay {
                    if positioning {
                        FieldCanvasInput(begin:beginField,move:moveField,cancel:cancelField,nudge:nudgeField)
                            .id(project.active)
                    }
                }
        } else { Text("无法合成页面，请检查图层") }
    }

    private func beginField(_ point: CGPoint) -> Bool {
        guard let hit = project.page.fieldHit(x:point.x,y:point.y,zoom:scale,selected:selectedField) else { return false }
        fieldDrag = hit
        selectedField = hit.index
        return true
    }

    private func cancelField() {
        draft = nil
        fieldDrag = nil
    }

    private func moveField(_ translation: CGSize, ending: Bool) {
        guard let fieldDrag else { return }
        let dx = Int((translation.width/scale).rounded())
        let dy = Int((translation.height/scale).rounded())
        let next = project.page.placingField(fieldDrag,dx:dx,dy:dy,snap:snapping,guides:referenceLines)
        if ending {
            if let next { project.page = next }
            cancelField()
        } else {
            draft = next
        }
    }

    private func nudgeField(_ dx: Int, _ dy: Int) {
        guard fieldDrag == nil else { return }
        if let next = project.page.placingField(FieldDrag(index:selectedField),dx:dx,dy:dy) { project.page = next }
    }

    private func update(_ value: DragGesture.Value) {
        guard !positioning else { return }
        if mode == 7 { return }
        if !canvasFocused { canvasFocused = true }
        if mode == 3 {
            box = CGRect(origin:value.startLocation,size:value.translation).standardized
            return
        }
        var next = draft ?? project.page
        if mode == 0 {
            if dragID == nil {
                let px = Int(value.startLocation.x/scale), py = Int(value.startLocation.y/scale)
                if let hit = next.layers.last(where: { l in
                    guard l.editable,px>=l.x,px<l.x+l.width,py>=l.y,py<l.y+l.height,
                          let image = try? l.pixels(project.assets) else { return false }
                    return image.pixel(px-l.x,py-l.y).a > 0
                }) {
                    dragID = hit.id
                    if !selected.contains(hit.id) { selection = hit.id }
                } else { selection = nil; return }
            }
            let dx = Int((value.translation.width/scale).rounded())
            let dy = Int((value.translation.height/scale).rounded())
            draft = project.page.arranged(selected, .move(dx, dy, snap: snapping), guides:referenceLines)
            return
        } else {
            func point(_ p:CGPoint) -> (Int,Int) {
                (max(0,min(panel.width-1,Int(p.x/scale))),max(0,min(panel.height-1,Int(p.y/scale))))
            }
            if mode == 4 {
                next = project.page
                guard next.addShape(shape, from:point(value.startLocation), to:point(value.location)) != nil else { return }
                draft = next
                return
            }
            if mode == 6 {
                if !sampled, let color = try? next.sampleInk(at:point(value.startLocation), assets:project.assets) {
                    ink = color
                    shape.outline = color
                    sampled = true
                }
                return
            }
            next.showInk = true
            if mode == 5 {
                guard draft == nil else { return }
                let p = point(value.startLocation)
                next.floodInk(x:p.0,y:p.1,color:ink)
                draft = next
                return
            }
            next.stroke(from:point(previous ?? value.startLocation),to:point(value.location),
                        color:mode == 1 ? ink : 0,size:brush)
            previous = value.location
        }
        draft = next
    }

    private func palette(_ title:String, _ value:Binding<Int>, original:Bool = false, colors:[RGBA] = StudioPage.colors) -> some View {
        VStack(alignment:.leading) {
            Text(title).font(.caption)
            HStack(spacing:4) {
                ForEach((original ? 0 : 1)..<10,id:\.self) { i in
                    let c = colors[i]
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

    private func layerRow(_ entry: LayerEntry) -> some View {
        let layer = entry.layer
        return HStack(spacing: 6) {
            if layer.editable && layer.groupID == nil {
                Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
                    .draggable(layer.id.uuidString).help("拖到另一图层调整顺序")
            }
            Button { project.page.setVisible(!layer.visible, for: layer.id) } label: {
                Image(systemName:layer.visible ? "eye" : "eye.slash")
            }.disabled(layer.isLocked).help("显示或隐藏整组")
            Button {
                project.page.setLocked(!layer.isLocked, for: layer.id)
            } label: {
                Image(systemName: layer.isLocked ? "lock.fill" : "lock.open")
            }.help(layer.isLocked ? "解锁" : "锁定")
            Button {
                let ids = project.page.members(of: layer.id)
                selectedIDs = selected.contains(layer.id) ? selected.subtracting(ids) : selected.union(ids)
                mode = 0
                canvasFocused = true
            } label: {
                Image(systemName: selected.contains(layer.id) ? "checkmark.circle.fill" : "circle")
            }.disabled(!layer.editable).help("切换多选")
            Button {
                selection = layer.id
                mode = 0
                canvasFocused = true
            } label: {
                HStack(spacing: 3) {
                    if layer.groupID != nil { Image(systemName:"square.stack.3d.up") }
                    Image(systemName:entry.symbol).foregroundStyle(.secondary)
                    Text(entry.title).lineLimit(1)
                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }.disabled(!layer.editable)
        }.buttonStyle(.plain).padding(5)
            .background(selected.contains(layer.id) ? Color.pink.opacity(0.15) : Color.clear,
                        in:RoundedRectangle(cornerRadius:5))
            .dropDestination(for: String.self) { values, _ in
                guard draft == nil, box == nil, values.count == 1,
                      let source = UUID(uuidString: values[0]) else { return false }
                var next = project.page
                guard next.reorderLayer(source, onto: layer.id) else { return false }
                project.page = next
                selection = source
                return true
            }
            .contextMenu {
                Button("重命名") {
                    nameDraft = layer.label ?? ""
                    renameID = layer.id
                }.disabled(layer.isLocked)
                Button(layer.isLocked ? "解锁" : "锁定") { project.page.setLocked(!layer.isLocked, for:layer.id) }
                Button(layer.groupID == nil ? "复制图层" : "复制整组") { duplicate([layer.id]) }
                    .disabled(!layer.editable || project.page.layers.count + project.page.members(of:layer.id).count > 64)
                Button(layer.groupID == nil ? "删除图层" : "删除整组", role:.destructive) {
                    remove([layer.id])
                }.disabled(!layer.editable)
            }
    }

    private var layerList: some View {
        let entries = project.page.layerEntries(assets:project.assets,filter:layerFilter,query:layerSearch)
        return VStack(alignment:.leading,spacing:8) {
            HStack {
                Text("图层  \(entries.count) / \(project.page.layers.count)").font(.headline)
                Spacer()
                Picker("筛选",selection:$layerFilter) {
                    ForEach(LayerFilter.allCases,id:\.self) { filter in Text(filter.rawValue).tag(filter) }
                }.labelsHidden().frame(width:90)
            }
            StudioSearch(prompt:"搜索图层、文字或素材",query:$layerSearch)
            if project.page.layers.isEmpty {
                Text("在左侧添加素材，或用上方工具绘制。").foregroundStyle(.secondary)
            } else if entries.isEmpty {
                Button("无匹配结果 · 清除筛选") { layerSearch = ""; layerFilter = .all }
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(spacing:2) {
                            ForEach(entries) { entry in layerRow(entry).id(entry.id) }
                        }
                    }.frame(height:min(188,CGFloat(entries.count)*31))
                    .onChange(of:selection) { _, id in
                        if let id { reader.scrollTo(id,anchor:.center) }
                    }
                }
            }
            selectionTools
            if mode != 4 { paintTools }
            if let i = index {
                Divider()
                controls(i)
            }
        }
    }

    @ViewBuilder private func properties(_ warnings: [String]) -> some View {
        if section == 0 {
            layerList
        } else if section == 1 {
            VStack(alignment:.leading,spacing:12) {
                Text("画布").font(.title3.bold())
                Button("主题与组件外观") { showingTheme = true }.disabled(busy || draft != nil || box != nil)
                palette("背景",$project.page.background,colors:page.palette)
                Divider()
                if mode == 4 { ShapeInspector(style:$shape,existingLayer:false); paintTools; Divider() }
                Toggle("手绘层",isOn:$project.page.showInk)
                Stepper("笔宽  \(brush) px",value:$brush,in:1...15,step:2)
                palette("画笔",$ink)
                Button("清空手绘") { confirmClear = true }
            }
        } else {
            exportSettings(warnings)
        }
    }

    private func exportSettings(_ warnings: [String]) -> some View {
        VStack(alignment:.leading,spacing:12) {
            fieldPanel(warnings)
            Divider()
            Text("静态页面").font(.headline)
            Toggle("UIF2 无损压缩",isOn:$compact)
            Button("导出当前页",action:export)
                .buttonStyle(.borderedProminent).disabled(busy || project.partition == 0 || (!compact && project.partition < project.singleBytes))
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

    private func fieldPanel(_ warnings: [String]) -> some View {
        let slot = selectedField
        let field = page.fields[slot]
        let value = Binding<LiveField>(get:{ project.page.fields[slot] },set:{ update in
            var adjusted = update
            adjusted.x = min(adjusted.x,panel.width-adjusted.width)
            adjusted.y = min(adjusted.y,panel.height-adjusted.height)
            project.page.fields[slot] = adjusted
        })
        return VStack(alignment:.leading,spacing:9) {
            HStack {
                Text("STM32 动态字段").font(.headline)
                Spacer()
                Button("检查全部页面") { reviewingFields = .manual }
                    .controlSize(.small).disabled(busy || draft != nil || fieldDrag != nil || box != nil)
            }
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
                if slot == 3 {
                    Picker("全工程文本字体",selection:Binding(get:{ project.labelFontSlot },set:{ newSlot in
                        var next = project
                        if next.selectLabelFont(newSlot) { project = next }
                    })) {
                        Text("默认字库").tag(Int?.none)
                        ForEach(project.faces.indices,id:\.self) { i in
                            let face = project.faces[i]
                            Text("槽 \(i) · \(face.name) · \(face.size) px").tag(Optional(i))
                        }
                    }
                    if project.faces.isEmpty {
                        Text("可在资源库生成自定义 Unicode 字形。").font(.caption).foregroundStyle(.secondary)
                    } else if project.labelFontSlot != nil {
                        Text("仅影响动态文本，缺字不会回退。保存为 v15 工程。").font(.caption).foregroundStyle(.secondary)
                    }
                }
                palette("文字颜色",value.color,colors:page.palette)
                Text("内置汉字高 24 px，数字高 14 px。文字放不下时固件返回错误。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Toggle("在画布上编辑字段",isOn:$editFields)
                .disabled(draft != nil || box != nil)
                .onChange(of:editFields) { _, active in
                    if active { mode = 0; canvasFocused = true }
                }
            if positioning {
                if field.enabled {
                    FieldAlignmentTools(page:$project.page,slot:slot)
                        .id(slot).disabled(fieldDrag != nil)
                }
                Text("拖右下角缩放，Esc 取消拖动。方向键移动 1 px，按住 ⇧ 移动 10 px。")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            } else {
                Toggle("显示字段边界",isOn:$guides)
            }
            Toggle("画布预览样例",isOn:$liveSamples)
            if sampling && project.page.fields.contains(where: { $0.enabled }) {
                FieldSamples(values:sampleBinding,project:$project,slot:slot,field:field,display:panel,
                             fit:samples.fieldFit(slot,assets:project.assets),
                             warnings:warnings + page.fieldOverlapWarnings,
                             expansion:project.page.expandedField(slot,values:samples,assets:project.assets),
                             apply:{ value.wrappedValue = $0 }).id(slot).disabled(fieldDrag != nil)
            }
            Divider()
            let actions = project.actionBindings
            let current = actions.filter { $0.page == project.active }
            Text("交互映射 · 本页 \(current.count) / 全部 \(actions.count)").font(.headline)
            let boardKeys = project.smartLockKeys
            if panel == .smartLock {
                Text("SmartLock · CY8CMBR3116").font(.callout.bold())
                Button { testingBoard = true } label: { Label("按键绑定与门锁模拟",systemImage:"rectangle.connected.to.line.below") }
                let unassigned = boardKeys.filter { $0.key == nil }.count
                if unassigned > 0 {
                    Text("工程有 \(unassigned) 个控件未分配实体按键").foregroundStyle(.orange)
                }
            }
            ForEach(current,id:\.action) { binding in
                VStack(alignment:.leading,spacing:2) {
                    HStack {
                        Text(binding.label + (binding.target == nil ? " · 未连接" : "")).lineLimit(1)
                        Spacer()
                        if let item = boardKeys.first(where:{ $0.binding.action == binding.action }) {
                            Text(item.description).foregroundStyle(item.key == nil ? Color.orange : Color.pink)
                        }
                    }
                    Text(binding.symbol).font(.caption.monospaced()).textSelection(.enabled).foregroundStyle(.secondary)
                }
            }
            if actions.contains(where:{ $0.kind == "keypad" }) {
                Text("键盘确认需接入业务验证回调。未接入时不会跳转。").font(.caption).foregroundStyle(.orange)
            }
            FlashButton(project:$project,scope:.runtime)
            Button("生成 STM32 工程文件") {
                if project.auditFields(values:samples).issueCount > 0 {
                    reviewingFields = .export
                } else {
                    runtime(samples)
                }
            }.buttonStyle(.borderedProminent)
                .disabled(busy || project.partition == 0 || draft != nil || fieldDrag != nil || box != nil)
            Text("含所有页面、字形、按键映射和 C99 运行时。静态导出不含交互逻辑。")
                .font(.caption).foregroundStyle(.secondary)
        }.controlSize(.small)
    }

    private func commit(_ next: StudioPage) {
        let old = project.page
        if [1,2,5].contains(mode) && old.ink == next.ink && old.showInk == next.showInk { return }
        if mode == 0 && old.layers.elementsEqual(next.layers, by: { $0.x == $1.x && $0.y == $1.y }) { return }
        project.page = next
    }

    private func layoutButton(_ title: String, _ layout: GroupLayout) -> some View {
        let available = project.page.arranged(selected, layout) != nil
        return Button(title) {
            if let next = project.page.arranged(selected, layout) { commit(next) }
        }.disabled(!available).help(available ? title : "请检查选区空间和图层可见范围")
    }

    @ViewBuilder private var paintTools: some View {
        let ids = selected
        let targets = project.page.layers.filter { ids.contains($0.id) && $0.editable && $0.shape != nil }
        if mode == 4 || !targets.isEmpty {
            VStack(alignment:.leading,spacing:5) {
                HStack {
                    if mode == 4 {
                        Button("复制外观") { copiedPaint = shape }
                        Button("用于新图形") {
                            if let source = copiedPaint { shape = shape.painted(from:source) }
                        }.disabled(copiedPaint == nil)
                    } else {
                        Button("复制外观") { copiedPaint = targets.first?.shape }
                            .disabled(targets.count != 1)
                        Button("应用到 \(targets.count) 个图形") {
                            guard let source = copiedPaint else { return }
                            var next = project.page
                            if next.applyPaint(source,to:ids) > 0 { project.page = next }
                        }.disabled(copiedPaint == nil)
                    }
                }.controlSize(.small)
                if let source = copiedPaint {
                    HStack(spacing:5) {
                        Text("已复制 · " + source.kind.rawValue).font(.caption)
                        let colors = [source.outline,source.kind.closed ? source.fill : 0,
                                      source.kind.closed && source.fill != 0 ? source.gradientEnd : 0]
                        ForEach(colors.indices,id:\.self) { i in
                            let value = colors[i]
                            if value != 0 {
                                let c = StudioPage.colors[value]
                                Circle().fill(Color(red:Double(c.r)/255,green:Double(c.g)/255,blue:Double(c.b)/255))
                                    .frame(width:12,height:12).overlay(Circle().stroke(.secondary,lineWidth:0.5))
                            }
                        }
                        Spacer()
                        Button { copiedPaint = nil } label: { Image(systemName:"xmark.circle") }
                            .buttonStyle(.plain).help("清除已复制的外观")
                    }
                }
            }
        }
    }

    private var selectionTools: some View {
        VStack(alignment:.leading, spacing:8) {
            HStack {
                Text("已选 \(selected.count)").monospacedDigit()
                Spacer()
                Button("全选") { selectedIDs = project.page.editableIDs; mode = 0; canvasFocused = true }
                    .disabled(project.page.editableIDs.isEmpty)
                Button("取消") { selection = nil }.disabled(selectedIDs.isEmpty)
            }
            if !selected.isEmpty {
                HStack {
                    Button("复制") { duplicate(selected) }.keyboardShortcut("d",modifiers:.command)
                        .disabled(project.page.layers.count + selected.count > 64)
                    Button("删除", role:.destructive) { remove(selected) }
                    Button("锁定") {
                        var next = project.page
                        for id in selected { next.setLocked(true, for:id) }
                        project.page = next
                        selection = nil
                    }
                }
            }
            if selected.count > 1 {
                let grouped = project.page.layers.contains { selected.contains($0.id) && $0.groupID != nil }
                Button(grouped ? "取消组合" : "组合") {
                    project.page.group(selected, together: !grouped)
                    canvasFocused = true
                }
                if !grouped {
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
            }
        }.controlSize(.small).font(.caption).disabled(draft != nil || box != nil)
    }

    @ViewBuilder private func controlSettings(_ value: Binding<PanelControl>, colors:[RGBA]) -> some View {
        let kind = value.wrappedValue.kind
        if kind == .button || kind == .keypad {
            Picker("按键外形",selection:Binding(get:{ value.wrappedValue.profile ?? .rounded },set:{ profile in
                value.wrappedValue.profile = profile == .rounded ? nil : profile
            })) {
                ForEach(ButtonProfile.allCases,id:\.self) { Text($0.rawValue) }
            }.pickerStyle(.segmented)
            Picker(kind == .keypad ? "满 6 位按 OK" : "跳转",selection:value.target) {
                Text("未设置").tag(nil as UInt32?)
                ForEach(project.sheets) { sheet in
                    Text(sheet.title).tag(Optional(sheet.id))
                }
            }
        }
        if kind == .button {
            Picker("按钮文字",selection:value.caption) {
                ForEach(["NEXT","BACK","HOME","OK","CANCEL","RESET","START"],id:\.self) { Text($0) }
            }
        }
        if kind == .progress {
            Stepper("进度 \(value.wrappedValue.percent)%",value:value.percent,in:0...100)
        }
        palette("控件颜色",value.accent,colors:colors)
    }

    private func controls(_ i:Int) -> some View {
        let l = page.layers[i]
        // Bind by persistent identity so undo or deletion cannot redirect a stale control.
        let binding = Binding<PageLayer>(get:{
            project.page.layers.first(where:{ $0.id == l.id }) ?? l
        },set:{ updated in
            guard let j = project.page.layers.firstIndex(where:{ $0.id == l.id && $0.editable && $0.groupID == nil }) else { return }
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
            if l.text != nil { Button("编辑文字…") { textRequest = l } }
            if let control = l.control {
                controlSettings(Binding(get: { binding.wrappedValue.control ?? control },
                                        set: { binding.wrappedValue.control = $0 }),colors:l.palette)
            } else if let current = l.shape {
                ShapeInspector(style: Binding(get: { binding.wrappedValue.shape ?? current }, set: { value in
                    var layer = binding.wrappedValue
                    layer.restyle(value,on:panel)
                    binding.wrappedValue = layer
                }),colors:l.palette)
            } else {
                palette("图层着色",binding.tint,original:true,colors:l.palette)
            }
            HStack {
                Button("上移") { reorder(1) }.disabled(i+1 == project.page.layers.count)
                Button("下移") { reorder(-1) }.disabled(i == 0)
                Button("居中") {
                    var centered = l
                    centered.move(toX:(panel.width-l.width)/2,y:(panel.height-l.height)/2,display:panel)
                    binding.wrappedValue = centered
                }

            }
        }.font(.caption)
    }

    private func duplicate(_ ids: Set<UUID>) {
        var next = project.page
        let copies = next.duplicateLayers(ids)
        guard !copies.isEmpty else { return }
        project.page = next
        selectedIDs = copies
        mode = 0
        canvasFocused = true
    }

    private func remove(_ ids: Set<UUID>) {
        project.page.deleteLayers(ids)
        selectedIDs.subtract(ids)
    }

    private func nudge(_ direction: MoveCommandDirection) {
        guard canvasFocused, mode == 0, draft == nil, positioning || !selected.isEmpty else { return }
        let step = NSEvent.modifierFlags.contains(.shift) ? 10 : 1
        let dx = direction == .left ? -step : direction == .right ? step : 0
        let dy = direction == .up ? -step : direction == .down ? step : 0
        if positioning {
            nudgeField(dx,dy)
            return
        }
        if let next = project.page.arranged(selected, .move(dx, dy, snap:false)) { commit(next) }
    }

    private func reorder(_ delta:Int) {
        guard let i = index, project.page.layers.indices.contains(i+delta) else { return }
        var next = project.page
        if next.reorderLayer(next.layers[i].id, onto:next.layers[i+delta].id) { project.page = next }
    }
}
#endif
