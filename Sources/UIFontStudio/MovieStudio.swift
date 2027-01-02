#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import UIResourceCore

struct MovieStudio: View {
    @Binding var project: StudioProject
    @Binding var open: Bool
    @State private var playing = false
    @State private var position = 0
    @State private var fps = 15
    @State private var fill = false
    @State private var delta = true
    @State private var looping = true
    @State private var busy = false
    @State private var note = ""
    @State private var askReplace = false
    @State private var pendingURL: URL?

    private var movie: [MovieFrame] { project.movie }
    private var count: Int { movie.count }
    private var index: Int { min(max(0,count-1),position) }
    private var total: Int { movie.reduce(0) { $0 + Int($1.milliseconds) } }

    var body: some View {
        HStack(spacing:20) {
            VStack(spacing:14) {
                HStack {
                    Button("返回资源库") { open = false }.studioAction().disabled(busy)
                    Spacer()
                    Text("动画工作室").font(.title2.bold())
                    Spacer()
                    Text("RGB565 · 240 × 240").font(.caption)
                }
                ZStack {
                    Color.black
                    if !movie.isEmpty {
                        Thumb(raster:movie[index].image()).frame(width:360,height:360)
                    } else {
                        Text("导入动画或载入 XYD 示例").foregroundStyle(.white)
                    }
                }.frame(minHeight:360).clipShape(RoundedRectangle(cornerRadius:14))
                timeline
            }
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:14) {
                    Text("素材导入").font(.headline)
                    Picker("视频采样",selection:$fps) {
                        ForEach([5,10,12,15,20,24,25,30],id:\.self) { Text("\($0) fps").tag($0) }
                    }
                    Toggle("居中裁切铺满（关闭时等比留黑）",isOn:$fill)
                    Button("导入 GIF / MP4 / MOV") { choose() }
                    Button("载入 XYD 开机动画") { request(nil) }
                    Text("最多 240 帧。GIF 默认使用原始时长，视频只取画面。").font(.caption)
                    Divider()
                    editing
                    Divider()
                    output
                }.disabled(busy)
                if busy { ProgressView("处理中…").padding() }
                Text(note).font(.caption).textSelection(.enabled).padding(.top)
            }.frame(width:275)
        }.padding(20).frame(minWidth:900,minHeight:640)
        .confirmationDialog("替换当前时间轴？",isPresented:$askReplace) {
            Button("替换",role:.destructive) { load(pendingURL) }
        }
        .task(id:playing) {
            guard playing else { return }
            while !Task.isCancelled && !movie.isEmpty {
                let delay = UInt64(movie[index].milliseconds)*1_000_000
                do { try await Task.sleep(nanoseconds:delay) } catch { return }
                if index+1<count { position = index+1 }
                else if looping { position = 0 }
                else { playing = false;return }
            }
        }
    }

    private var timeline: some View {
        VStack {
            HStack {
                Button(playing ? "暂停" : "播放") {
                    if !playing && index+1==count { position=0 }
                    playing.toggle()
                }
                Toggle("循环",isOn:$looping)
                Slider(value:Binding(get:{ Double(index) },set:{ playing=false; position=Int($0) }),
                       in:0...Double(max(1,count-1)),step:1).disabled(count<2)
                Text("\(count == 0 ? 0 : index+1) / \(count) · \(total) ms").monospacedDigit()
            }.padding(9).studioSurface()
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    LazyHStack {
                        ForEach(movie.indices,id:\.self) { i in
                            Button {
                                playing = false
                                position = i
                            } label: {
                                VStack {
                                    Thumb(raster:movie[i].image()).frame(width:58,height:58)
                                    Text("\(movie[i].milliseconds) ms").font(.caption2)
                                }.padding(4).background(i == index ? Color.accentColor.opacity(0.3) : Color.clear)
                            }.buttonStyle(.plain).id(i)
                        }
                    }
                }.frame(height:104).onChange(of:index) { _, i in proxy.scrollTo(i,anchor:.center) }
            }
        }.disabled(busy || count==0)
    }

    @ViewBuilder private var editing: some View {
        if !movie.isEmpty {
            Text("时间轴").font(.headline)
            Stepper("当前帧 \(movie[index].milliseconds) ms",value:Binding<Int>(
                get:{ Int(movie[index].milliseconds) },
                set:{ playing=false; let i=index; project.movie[i].milliseconds=UInt16($0) }),
                in:1...65535,step:5)
            Button("全部调整为 \(fps) fps") {
                playing = false
                var frames = movie
                for i in frames.indices {
                    frames[i].milliseconds = UInt16((i+1)*1000/fps - i*1000/fps)
                }
                project.movie = frames
            }
            HStack {
                Button("前移") { move(-1) }.disabled(index==0)
                Button("后移") { move(1) }.disabled(index+1>=count)
                Button("删除帧") {
                    playing=false
                    let i=index
                    project.movie.remove(at:i)
                    position=min(i,count-1)
                }.disabled(count<2)
            }
        }
    }

    private var output: some View {
        VStack(alignment:.leading,spacing:10) {
            Text("UIF2 动画包").font(.headline)
            Toggle("仅更新变化区域",isOn:$delta)
            Text("原始像素 \((count*115200).formatted()) B")
            Text("可用分区 \(project.partition.formatted()) B · 0x" + project.baseHex)
            FlashButton(project:$project,scope:.movie,delta:delta)
            HStack {
                Button("测算容量") { compile(nil) }
                Button("导出动画包") { save() }.studioAction(primary: true)
            }.disabled(count==0 || project.partition==0)
        }
    }

    private func move(_ step:Int) {
        playing = false
        let old=index
        project.movie.swapAt(old,old+step)
        position=old+step
    }
    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.gif,.mpeg4Movie,.quickTimeMovie]
        if panel.runModal() == .OK,let url=panel.url { request(url) }
    }
    private func request(_ url:URL?) {
        playing=false
        pendingURL=url
        if count>0 { askReplace=true } else { load(url) }
    }
    private func load(_ url:URL?) {
        let rate=fps, crop=fill
        busy=true
        Task { @MainActor in
            defer { busy=false }
            do {
                let frames = try await Task.detached(priority:.userInitiated) {
                    if let url { return try await MovieImport.read(url,fps:rate,fill:crop) }
                    return try AnimationCompiler.boot()
                }.value
                position=0
                project.movie=frames
                note="已载入 \(frames.count) 帧"
            } catch { note=error.localizedDescription }
        }
    }
    private func save() {
        let panel=NSOpenPanel()
        panel.canChooseFiles=false
        panel.canChooseDirectories=true
        panel.canCreateDirectories=true
        if panel.runModal() == .OK,let folder=panel.url { compile(folder) }
    }
    private func compile(_ folder:URL?) {
        guard let base=UInt32(project.baseHex,radix:16) else { return }
        playing=false
        busy=true
        let frames=movie, partial=delta, limit=project.partition
        Task { @MainActor in
            defer { busy=false }
            do {
                let result = try await Task.detached(priority:.userInitiated) { () throws -> (Int,URL?) in
                    guard let folder else {
                        let items = try AnimationCompiler.patches(frames,delta:partial)
                        return (try Pack.compressed(items,format:.rgb565,capacity:Int(UInt32.max),baseAddress:base).0.count,nil)
                    }
                    let fm=FileManager.default
                    let temp=folder.appendingPathComponent(".tmp-"+UUID().uuidString)
                    let dest=folder.appendingPathComponent("Animation-"+UUID().uuidString)
                    try fm.createDirectory(at:temp,withIntermediateDirectories:false)
                    defer { try? fm.removeItem(at:temp) }
                    let manifest=try AnimationCompiler.export(frames,delta:partial,to:temp,capacity:limit,base:base)
                    try fm.moveItem(at:temp,to:dest)
                    return (manifest.totalBytes,dest)
                }.value
                note="本次编译 \(result.0.formatted()) B · " + (result.0<=limit ? "容量充足" : "超出分区")
                if let dest=result.1 { NSWorkspace.shared.activateFileViewerSelecting([dest]) }
            } catch { note=error.localizedDescription }
        }
    }
}
#endif
