#if os(macOS)
import SwiftUI
import AppKit
import Combine
import UniformTypeIdentifiers
import UIResourceCore

extension Raster {
    var cgImage:CGImage? {let data=Data(bytes) as CFData;guard let p=CGDataProvider(data:data) else{return nil};return CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:width*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.last.rawValue),provider:p,decode:nil,shouldInterpolate:false,intent:.defaultIntent)}
    var nsImage:NSImage {cgImage.map{NSImage(cgImage:$0,size:NSSize(width:CGFloat(width),height:CGFloat(height)))} ?? NSImage()}
    static func from(_ image:CGImage, width:Int,height:Int,mask:Bool=false)->Raster? {guard (1...1024).contains(width),(1...1024).contains(height) else{return nil};var bytes=[UInt8](repeating:0,count:width*height*4);let ok=bytes.withUnsafeMutableBytes{ b -> Bool in guard let ctx=CGContext(data:b.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue|CGBitmapInfo.byteOrder32Big.rawValue) else{return false};ctx.interpolationQuality = .high;ctx.draw(image,in:CGRect(x:0,y:0,width:CGFloat(width),height:CGFloat(height)));return true};guard ok else{return nil};for i in stride(from:0,to:bytes.count,by:4){let a=Int(bytes[i+3]);if mask{bytes[i]=255;bytes[i+1]=255;bytes[i+2]=255}else if a>0 && a<255 {for j in 0..<3 {bytes[i+j]=UInt8(min(255,(Int(bytes[i+j])*255+a/2)/a))}}};return Raster(width:width,height:height,rgba:bytes)}
}
struct Thumb:View {let raster:Raster;var body:some View{Image(nsImage:raster.nsImage).resizable().interpolation(.none).aspectRatio(contentMode:.fit)}}
extension UTType {
    static let studioProject = UTType(exportedAs:"local.xyd.uifontstudio.project", conformingTo:.data)
}

struct ProjectDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.studioProject] }
    var project = StudioProject()

    init() {}
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw ProjectError.invalid }
        project = try StudioProject(data:data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents:try project.encoded())
    }
}

struct Studio: View {
    @Binding var project: StudioProject
    @State private var settings = false
    @State private var linking = false
    @State private var animating = false
    @State private var editing = false
    @State private var compact = false
    @State private var exporting = false
    @State private var category = ResourceLibrary.home
    @State private var inspecting = false
    @State private var section = 0
    @AppStorage("studio.library.list") private var listView = false
    @State private var search = ""
    @State private var focus: UInt32 = 0x30000
    @State private var status = "就绪"
    @State private var newSize = 32
    @State private var playing = false
    @State private var animationIndex = 0
    private var assets: [Asset] { project.assets }
    private var chosen: [Asset] { project.chosen }
    private var partition: Int { project.partition }
    private var current:Asset?{assets.first{$0.id==focus}}
    private var chosenFormat:PixelFormat?{PixelFormat.allCases.first{$0.label==project.format}}
    private var estimate:Int{32+chosen.count*32+chosen.reduce(0){sum,a in let f=chosenFormat ?? .automatic(a);let stride=f == .mono1 ? (a.raster.width+7)/8:a.raster.width*(f == .rgb565 ? 2:1);let n=stride*a.raster.height;return sum+n+(4-n%4)%4}}
    var body:some View {
        if linking {
            LinkView(open:$linking,projectBase:project.baseHex)
        } else if animating {
            MovieStudio(project:$project,open:$animating)
        } else if editing {
            PageEditor(project:$project, editing:$editing, compact:$compact, export:{ exportPack(pageOnly:true) }, exportAll:{ exportPack(allPages:true) }, runtime:{ exportRuntime(values:$0) },
                       png:{
                           do { exportPNG(try project.pageAsset()) }
                           catch { status = error.localizedDescription }
                       }, busy:exporting,status:status)
        } else { browser }
    }

    private var browser: some View {
        let library = ResourceLibrary(assets,category:category,query:search,selected:project.selected)
        return NavigationSplitView {
            LibrarySidebar(library:library,category:$category,search:$search,count:project.selected.count,
                           openEditor:{ playing = false; editing = true },
                           openMovie:{ playing = false; animating = true },
                           openDevice:{ playing = false; linking = true })
        } detail: {
            HStack(spacing:0) {
                gallery(library)
                if inspecting { Divider(); inspector }
            }
        }
        .tint(.pink)
        .onChange(of:category) { playing = false }
        .onChange(of:project.assets.count) {
            if ![ResourceLibrary.home,ResourceLibrary.all,ResourceLibrary.queue].contains(category),
               !assets.contains(where: { $0.category == category }) { category = ResourceLibrary.home }
        }
        .toolbar {
            ToolbarItemGroup {
                Button { playing=false; editing=true } label: { Label("页面",systemImage:"square.on.square") }
                    .keyboardShortcut("e",modifiers:[.command,.shift]).help("页面编辑器")
                Button { playing=false; animating=true } label: { Label("动画",systemImage:"film") }
                    .keyboardShortcut("m",modifiers:[.command,.shift]).help("动画工作室 · 240 × 240")
                Button { playing=false; linking=true } label: { Label("设备",systemImage:"cable.connector") }
                    .keyboardShortcut("d",modifiers:[.command,.shift]).help("串口与 Flash 分区")
                Button { settings=true } label: { Label(project.display.label,systemImage:"display") }
                    .keyboardShortcut(",",modifiers:[.command,.shift]).help("屏幕与 Flash 设置")
            }
            ToolbarItemGroup(placement:.primaryAction) {
                Button { inspecting.toggle() } label: { Label("检查器",systemImage:"sidebar.right") }
                    .keyboardShortcut("i",modifiers:[.command,.option]).help("显示或隐藏检查器")
                Button { importImages() } label: { Label("导入",systemImage:"square.and.arrow.down") }
                    .keyboardShortcut("i",modifiers:.command).help("导入图片或 SVG")
                Button { exportPack() } label: { Label("导出",systemImage:"square.and.arrow.up") }
                    .keyboardShortcut("e",modifiers:.command)
                    .disabled(exporting || (!compact && estimate>partition) || partition==0)
            }
        }
        .sheet(isPresented:$settings) { DisplaySettings(project:$project) }
        .frame(minWidth:900,minHeight:620)
        .task(id:playing) {
            guard playing else { return }
            let frames = assets.filter { $0.kind == .animation }.sorted { $0.id < $1.id }
            guard !frames.isEmpty else { return }
            while !Task.isCancelled {
                for (index,frame) in frames.enumerated() {
                    animationIndex = index
                    do { try await Task.sleep(nanoseconds:UInt64(max(1,frame.duration)) * 1_000_000) }
                    catch { return }
                }
            }
        }
    }
    private func addLayer(_ a:Asset) {
        guard project.page.layers.count<64 else { return }
        let layer=PageLayer(a,display:project.display)
        project.page.layers.append(layer)
        playing=false
        editing=true
    }

    private func select(_ id:UInt32) {
        if project.selected.contains(id) { project.selected.remove(id) }
        else { project.selected.insert(id) }
    }

    private func choose(_ asset: Asset) {
        focus = asset.id
        playing = false
        animationIndex = 0
    }

    private func tile(_ a: Asset, list: Bool = false) -> some View {
        LibraryTile(asset:a,focused:focus == a.id,checked:project.selected.contains(a.id),list:list,
                    choose:{ choose(a) },toggle:{ select(a.id) })
            .contextMenu {
                Button("添加到当前页面") { addLayer(a) }.disabled(project.page.layers.count >= 64)
                Button(project.selected.contains(a.id) ? "取消导出选择" : "选择导出") { select(a.id) }
                Button("导出 PNG") { exportPNG(a) }
            }.id(a.id)
    }

    private func gallery(_ library: ResourceLibrary) -> some View {
        let items = library.items
        return VStack(spacing:0) {
            HStack(alignment:.center,spacing:12) {
                VStack(alignment:.leading,spacing:4) {
                    Text(search.isEmpty ? category : "搜索结果").font(.system(size:27,weight:.bold)).lineLimit(1)
                    Text("\(items.count) 项 · " + (project.selected.isEmpty ? "默认导出全部" : "已勾选 \(project.selected.count) 项"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Picker("视图",selection:$listView) {
                    Image(systemName:"square.grid.2x2").tag(false).accessibilityLabel("网格")
                    Image(systemName:"list.bullet").tag(true).accessibilityLabel("列表")
                }.labelsHidden().pickerStyle(.segmented).frame(width:78)
                Menu {
                    Button("勾选当前结果") { project.selected.formUnion(items.map(\.id)) }.disabled(items.isEmpty)
                    Button("清空勾选，恢复导出全部") { project.selected.removeAll() }.disabled(project.selected.isEmpty)
                    Divider()
                    Button("导入与图标设置") { section = 0; inspecting = true }
                    Button("生成字形") { section = 1; inspecting = true }
                    Button("导出设置") { section = 2; inspecting = true }
                } label: { Image(systemName:"ellipsis.circle").font(.title2) }
                .menuStyle(.borderlessButton).fixedSize().accessibilityLabel("资源操作")
            }.padding(.horizontal,22).padding(.vertical,16)
            Divider().padding(.horizontal,22)
            if !inspecting && (exporting || status != "就绪") {
                HStack {
                    if exporting { ProgressView().controlSize(.small) }
                    Text(exporting ? "正在导出…" : status).lineLimit(2).textSelection(.enabled)
                    Spacer()
                    if !exporting {
                        Button { status = "就绪" } label: { Image(systemName:"xmark.circle.fill") }
                            .buttonStyle(.plain).accessibilityLabel("关闭提示")
                    }
                }.font(.caption).padding(.horizontal,22).padding(.top,8)
            }
            ScrollViewReader { proxy in
                if items.isEmpty {
                    VStack(spacing:12) {
                        Image(systemName:category == ResourceLibrary.queue ? "checkmark.circle" : "magnifyingglass").font(.largeTitle)
                        Text(category == ResourceLibrary.queue && project.selected.isEmpty ? "尚未勾选资源" : "没有匹配的素材")
                        Button("返回浏览") { search = ""; category = ResourceLibrary.home }
                    }.frame(maxWidth:.infinity,maxHeight:.infinity)
                } else {
                    ScrollView {
                        if library.shelves && !listView {
                            LazyVStack(alignment:.leading,spacing:22) {
                                ForEach(library.categories,id:\.self) { name in
                                    shelf(name,assets:library.groups[name] ?? [])
                                }
                            }.padding(.vertical,16)
                        } else if listView {
                            LazyVStack(spacing:3) {
                                ForEach(items) { a in tile(a,list:true) }
                            }.padding(16)
                        } else {
                            LazyVGrid(columns:[GridItem(.adaptive(minimum:116,maximum:178),spacing:16)],spacing:20) {
                                ForEach(items) { a in tile(a) }
                            }.padding(22)
                        }
                    }.id(category + "/" + search)
                }
                if let index = items.firstIndex(where: { $0.id == focus }) {
                    transport(items,index:index) { next in
                        choose(next)
                        if library.shelves && !listView { proxy.scrollTo(next.category,anchor:.top) }
                        else { proxy.scrollTo(next.id,anchor:.center) }
                    }
                }
            }
        }.background(Color(nsColor:.textBackgroundColor))
        .onAppear {
            if !items.contains(where: { $0.id == focus }), let first = items.first { choose(first) }
        }
        .onChange(of:items.map(\.id)) { _, ids in
            if !ids.contains(focus) {
                playing = false
                if let first = items.first { choose(first) } else { focus = UInt32.max }
            }
        }
    }

    private func shelf(_ name:String, assets:[Asset]) -> some View {
        let size: CGFloat = name == "整屏模板" ? 164 : 114
        return VStack(alignment:.leading,spacing:10) {
            Button {
                category = name
                if let first = assets.first { choose(first) }
            } label: {
                HStack(spacing:6) {
                    Text(name).font(.title2.bold())
                    Image(systemName:"chevron.right").font(.headline).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(assets.count) 项").foregroundStyle(.secondary).font(.caption)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.horizontal,22)
            ScrollViewReader { row in
                ScrollView(.horizontal,showsIndicators:false) {
                    LazyHStack(alignment:.top,spacing:16) {
                        ForEach(assets) { a in tile(a).frame(width:size) }
                    }.padding(.horizontal,22)
                }.frame(height:size+48)
                .onChange(of:focus) { _, id in
                    if assets.contains(where:{ $0.id == id }) { row.scrollTo(id,anchor:.center) }
                }
            }
        }.id(name)
    }

    private func previewImage(_ a: Asset) -> Raster {
        guard playing, a.kind == .animation else { return a.raster }
        return assets.first { $0.id == 0x40000+UInt32(animationIndex) }?.raster ?? a.raster
    }

    private func transport(_ items:[Asset],index:Int,move:@escaping (Asset)->Void) -> some View {
        let a = items[index]
        return HStack(spacing:10) {
            Thumb(raster:previewImage(a)).frame(width:46,height:46).background(.black).clipShape(RoundedRectangle(cornerRadius:6))
            VStack(alignment:.leading,spacing:3) {
                Text(a.libraryTitle).font(.headline)
                Text(a.category).font(.caption).foregroundStyle(.secondary)
            }.lineLimit(1)
            Spacer()
            Button { move(items[index-1]) } label: { Image(systemName:"backward.fill") }
                .disabled(index == 0).help("上一项")
            if a.kind == .animation {
                Button { playing.toggle(); animationIndex = 0 } label: {
                    Image(systemName:playing ? "stop.fill" : "play.fill")
                }.help(playing ? "停止动画" : "播放动画")
            }
            Button { move(items[index+1]) } label: { Image(systemName:"forward.fill") }
                .disabled(index+1 >= items.count).help("下一项")
            Divider().frame(height:24)
            Button { addLayer(a) } label: { Image(systemName:"plus.square.on.square") }
                .help("添加到当前页面").disabled(project.page.layers.count >= 64)
            Button { if !inspecting { section = 0 }; inspecting.toggle() } label: { Image(systemName:"sidebar.right") }.help("显示或隐藏检查器")
        }.buttonStyle(.plain).font(.title3).padding(.horizontal,16).padding(.vertical,10)
            .background(.bar).overlay(alignment:.top) { Divider() }
    }

    private var inspector: some View {
        VStack(spacing:0) {
            Picker("检查器",selection:$section) {
                Text("素材").tag(0)
                Text("字形").tag(1)
                Text("导出").tag(2)
            }.pickerStyle(.segmented).labelsHidden().padding(14)
            ScrollView {
                VStack(alignment:.leading,spacing:14) {
                    if section == 0 { assetPanel }
                    else if section == 1 { glyphPanel }
                    else { exportPanel }
                }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,16).padding(.bottom,14)
            }
            Divider()
            VStack(alignment:.leading,spacing:8) { exportActions }
                .frame(maxWidth:.infinity,alignment:.leading).padding(14)
        }.frame(width:286).background(Color(nsColor:.windowBackgroundColor))
    }

    @ViewBuilder private var assetPanel: some View {
        if let a = current {
            Thumb(raster:previewImage(a)).frame(width:240,height:210).frame(maxWidth:.infinity)
                .background(.black).clipShape(RoundedRectangle(cornerRadius:10))
            Text(a.name).font(.headline).textSelection(.enabled)
            HStack {
                Text(String(format:"ID 0x%08X",a.id))
                Spacer()
                Text("\(a.raster.width) × \(a.raster.height)")
            }.font(.caption.monospaced())
            HStack {
                Button("添加到页面") { addLayer(a) }.disabled(project.page.layers.count >= 64)
                Button("导出 PNG") { exportPNG(a) }
            }
            if a.kind == .icon || a.kind == .component {
                Stepper("新尺寸 \(newSize) px",value:$newSize,in:8...240)
                Button("生成等比缩放副本") {
                    let h = max(1,Int(Double(newSize)*Double(a.raster.height)/Double(a.raster.width)))
                    guard h <= 1024 else { status = "高度超过 1024"; return }
                    add(a.name+"_\(newSize)","自定义资源",a.kind,a.raster.resized(newSize,h))
                }
            }
            Divider()
        }
        Text("导入与扩展").font(.headline)
            Stepper("导入长边 \(project.imageSize) px",value:$project.imageSize,in:16...480,step:16)
            Button("添加门锁传感器图标 · 12 项") {
                do {
                    try project.installSensorIcons()
                    category="门锁传感器"
                    search=""
                    status="门锁传感器图标已加载"
                } catch { status=error.localizedDescription }
            }
            Button("添加设备图标组 · 18 项") {
                do {
                    try project.installDeviceIcons()
                    category = "设备扩展"
                    search = ""
                    status = "已加载电量、信号和加载环"
                } catch { status = error.localizedDescription }
            }
    }
    @ViewBuilder private var glyphPanel: some View {
        Button("仅选中所有页面的文本层字形") {
            let ids = project.textGlyphIDs
            guard !ids.isEmpty else { status = "工程中还没有文本层"; return }
            project.selected = ids
            status = "已选中 \(ids.count) 个去重字形，未包含动态字段"
        }
        Text("自定义字形").font(.headline);TextField("PostScript 字体名（留空：系统字体预览）",text:$project.fontName);TextEditor(text:$project.chars).frame(height:65).border(Color.secondary.opacity(0.3));Stepper("字号 \(project.glyphSize) px",value:$project.glyphSize,in:8...64);Button("生成 Unicode 字形"){makeGlyphs()};Text("自动格式下，新字形使用 A8。导出前请确认所选字体允许设备字库再分发。每次最多 2048 个 Unicode 标量。系统字体仅用于预览/有授权的导出。 ").font(.caption).foregroundStyle(.secondary)
    }
    private var exportPanel: some View {
        VStack(alignment:.leading,spacing:10) {
            Text("导出设置").font(.headline)
            Toggle("UIF2 无损压缩",isOn:$compact)
            Picker("格式",selection:$project.format) {
                Text("自动").tag("自动")
                ForEach(PixelFormat.allCases,id:\.self) { Text($0.label).tag($0.label) }
            }
            TextField("Flash 起始地址 (HEX)",text:$project.baseHex)
            Text("默认 0x200000。请确认和已有数据不重叠。").font(.caption)
            Text("分区容量 \(partition.formatted()) B · 导出 \(chosen.count) 项").font(.caption)
            ProgressView(value:Double(min(estimate,max(1,partition))),total:Double(max(1,partition)))
            Text("原始 \(estimate.formatted()) B").font(.caption)
            if partition == 0 {
                Text("地址无效，请填写 4 KiB 对齐的十六进制地址").foregroundStyle(.red)
            } else if compact {
                Text("按压缩后大小检查容量。设备需升级 UIF2 读取库。").font(.caption)
            } else if estimate > partition {
                Text("超出分区容量").foregroundStyle(.red)
            }
        }
    }

    @ViewBuilder private var exportActions: some View {
        Text(project.selected.isEmpty ? "默认导出全部资源" : "将导出勾选的 \(project.selected.count) 项").font(.caption)
        Button("导出 BIN + H + JSON") { exportPack() }
            .studioAction(primary: true)
            .disabled(exporting || (!compact && estimate>partition) || partition==0)
        if exporting { ProgressView("正在导出…") }
        Text(status).font(.caption).textSelection(.enabled)
    }
    private func add(_ name:String,_ category:String,_ kind:ResourceKind,_ raster:Raster) {
        do {
            focus = try project.add(name:name, category:category, kind:kind, raster:raster)
            search = ""; self.category = category
            status = "已创建副本"
        } catch { status = error.localizedDescription }
    }
    private func importImages(){let p=NSOpenPanel();p.allowedContentTypes=[.png,.jpeg,.bmp,.tiff,.svg];p.allowsMultipleSelection=true;guard p.runModal() == .OK else{return};var batch = project;var n=0;for url in p.urls{guard let im=NSImage(contentsOf:url),let cg=im.cgImage(forProposedRect:nil,context:nil,hints:nil)else{continue};let s=Double(project.imageSize)/Double(max(cg.width,cg.height));let w=max(1,Int(Double(cg.width)*s)),h=max(1,Int(Double(cg.height)*s));if let r=Raster.from(cg,width:w,height:h){do { focus = try batch.add(name:url.deletingPathExtension().lastPathComponent,category:"导入图片",kind:.image,raster:r); n+=1 } catch {status=error.localizedDescription;return}}};project=batch;search="";category="导入图片";status="导入 \(n) / \(p.urls.count) 张图片"}
    private func makeGlyphs(){let scalars=Array(Set(project.chars.unicodeScalars)).sorted{$0.value<$1.value};guard scalars.count<=2048 else{status="字形数量超过 2048";return};let size=CGFloat(project.glyphSize);let font:NSFont;if project.fontName.isEmpty{font=NSFont.systemFont(ofSize:size)}else{guard let f=NSFont(name:project.fontName,size:size)else{status="字体未找到";return};font=f};var batch = project;var n=0;for sc in scalars where sc.value>=32 && sc.value != 127 {let t=NSAttributedString(string:String(sc),attributes:[.font:font,.foregroundColor:NSColor.white]);let width=max(project.glyphSize,Int(ceil(t.size().width))+4),height=project.glyphSize*2;let im=NSImage(size:NSSize(width:CGFloat(width),height:CGFloat(height)),flipped:false){_ in t.draw(at:NSPoint(x:2,y:CGFloat(height)-ceil(t.size().height)-2));return true};guard let cg=im.cgImage(forProposedRect:nil,context:nil,hints:nil),let r=Raster.from(cg,width:width,height:height,mask:true)else{continue};do {
            focus = try batch.setGlyph(sc,font:font.fontName,size:project.glyphSize,raster:r,
                                       advance:UInt16(min(65535,Int(ceil(t.size().width))+2)))
        } catch { status=error.localizedDescription;return };n+=1};project=batch;search="";category="Unicode 字库";status="已生成/更新 \(n) 个字形（仅更新同字体、同字号的同码位）"}
    private func exportPNG(_ a:Asset){let p=NSSavePanel();p.allowedContentTypes=[.png];p.nameFieldStringValue=a.name+".png";guard p.runModal() == .OK,let u=p.url,let cg=a.raster.cgImage,let d=NSBitmapImageRep(cgImage:cg).representation(using:.png,properties:[:])else{return};do{try d.write(to:u,options:.atomic);status="PNG 已导出"}catch{status=error.localizedDescription}}
    @MainActor private func exportRuntime(values:PreviewValues) {
        guard !exporting,partition > 0 else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "选择 STM32 导出目录"
        guard panel.runModal() == .OK,let parent = panel.url else { return }
        let target = parent.appendingPathComponent("Runtime-" + UUID().uuidString,isDirectory:true)
        let frozen = project
        exporting = true
        Task { @MainActor in
            defer { exporting = false }
            do {
                let size = try await Task.detached(priority:.userInitiated) {
                    try frozen.exportRuntime(to:target,values:values).totalBytes
                }.value
                status = "已生成 C99 运行时、字段检查报告及 \(size.formatted()) B 资源包"
                NSWorkspace.shared.activateFileViewerSelecting([target])
            } catch { status=error.localizedDescription }
        }
    }

    @MainActor private func exportPack(pageOnly:Bool = false, allPages:Bool = false) {
        guard !exporting, partition > 0, compact || (allPages ? project.pageBytes : (pageOnly ? project.singleBytes : estimate)) <= partition,
              let address = UInt32(project.baseHex, radix:16) else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "选择导出文件夹"
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        let frozen = project, useCompression = compact
        let mode: PixelFormat? = (pageOnly || allPages) ? .rgb565 : chosenFormat
        let limit = partition
        let target = folder.appendingPathComponent("UIF-" + UUID().uuidString, isDirectory:true)
        exporting = true
        Task { @MainActor in
            defer { exporting = false }
            do {
                let resultInfo = try await Task.detached(priority:.userInitiated) {
                    let snapshot: [Asset]
                    if allPages { snapshot = try frozen.pageAssets(compact:useCompression) }
                    else if pageOnly { snapshot = [try frozen.pageAsset()] }
                    else { snapshot = frozen.chosen }
                    let fm = FileManager.default
                    let temp = folder.appendingPathComponent(".tmp-" + UUID().uuidString, isDirectory:true)
                    try fm.createDirectory(at:temp, withIntermediateDirectories:false)
                    defer { try? fm.removeItem(at:temp) }
                    let result = try Pack.export(snapshot, to:temp, format:mode, capacity:limit, baseAddress:address, compact:useCompression)
                    let index = frozen.fontIndex(for:result)
                    if !index.isEmpty {
                        let encoder = JSONEncoder()
                        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
                        try encoder.encode(index).write(to:temp.appendingPathComponent("ui_fonts.json"),options:.atomic)
                    }
                    try fm.moveItem(at:temp, to:target)
                    return (result.entries.count,result.totalBytes,result.originalBytes)
                }.value
                status = "已导出 \(resultInfo.0) 项，共 \(resultInfo.1) B"
                if let raw = resultInfo.2 {
                    status += String(format:" · 原始 %d B · 节省 %.2f%%",raw,100.0 * Double(raw-resultInfo.1)/Double(raw))
                }
                NSWorkspace.shared.activateFileViewerSelecting([target])
            } catch { status = error.localizedDescription }
        }
    }
}

@main struct UIFontStudioApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: ProjectDocument()) { file in
            Studio(project:file.$document.project)
        }
        .defaultSize(width:1180, height:780)
        .commands { ProjectCopyCommands() }
    }
}
#else
@main struct UnsupportedPlatform {static func main(){print("UIFontStudio requires macOS; use uiresource CLI on Linux.")}}
#endif
