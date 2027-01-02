#if os(macOS)
import SwiftUI
import Combine
import UniformTypeIdentifiers
import UIResourceCore

struct LinkView:View {
    @Binding var open:Bool
    let projectBase:String
    let reservations:[FlashReservation]
    private var blocked:Bool {
        !file.isEmpty && rounded > FlashPlan.capacity(at:Int(partition.base),avoiding:reservations)
    }
    @State private var paths:[String]=[]
    @State private var path=""
    @State private var baud=115200
    @State private var partition=LinkSession.Partition()
    @State private var file=Data()
    @State private var filename=""
    @State private var declared:UInt32?
    @State private var status="选择串口后读取设备分区。"
    @State private var confirm=false
    @State private var session:LinkSession?
    @State private var progress:Double=0
    @State private var detail=""
    @State private var operation=UUID()

    private var busy:Bool { session != nil }
    private var rounded:Int { (file.count+4095)/4096*4096 }
    private var expected:UInt32? { declared ?? UInt32(projectBase,radix:16) }
    private var ready:Bool {
        !path.isEmpty && !file.isEmpty && partition.span >= UInt32(rounded) && expected == partition.base
    }
    private func hex(_ v:UInt32)->String { String(format:"0x%06X",v) }
    var body:some View {
        VStack(alignment:.leading,spacing:20) {
            HStack {
                Button("返回资源库") { open=false }.studioAction().disabled(busy)
                Spacer()
                Button("导出 STM32 接收端") { receiver() }.studioAction().disabled(busy)
            }
            Text("设备连接").font(.largeTitle.bold())
            Text("USART · 8N1   /   W25Q64 · 8 MiB   /   UDL1").foregroundStyle(.secondary)
            GroupBox("串口") {
                HStack {
                    Picker("",selection:$path) {
                        Text("选择设备").tag("")
                        ForEach(paths,id:\.self) { Text($0).tag($0) }
                    }.labelsHidden()
                    Button("刷新") { scan() }
                    Picker("波特率",selection:$baud) {
                        ForEach([9600,57600,115200],id:\.self) { Text(String($0)).tag($0) }
                    }.frame(width:170)
                    Button("读取分区") { start(0) }.disabled(path.isEmpty)
                }.padding(10)
            }.disabled(busy)
            GroupBox("资源与分区") {
                VStack(alignment:.leading,spacing:14) {
                    HStack {
                        Button("选择 UIF1 / UIF2 文件") { choose() }.disabled(busy)
                        Text(filename).lineLimit(1)
                        Spacer()
                        Text("\(file.count.formatted()) B  ·  \(rounded/4096) 个扇区")
                    }
                    map
                    Text("目标基址 " + (expected.map(hex) ?? "无效") + (declared == nil ? "（当前工程）" : "（同目录清单）"))
                    if partition.span>0 {
                        Text("设备允许区间  [\(hex(partition.base)), \(hex(partition.base+partition.span)))  ·  \(partition.span.formatted()) B")
                        if ready && blocked { Text("擦除范围与工程保留区重叠，仅允许只读比对。").foregroundStyle(.red) }
                        if !file.isEmpty && !ready { Text("基址不一致或容量不足，已禁止传输").foregroundStyle(.red) }
                    }
                }.padding(10)
            }
            HStack {
                Button("只读比对") { start(1) }.studioAction().disabled(!ready || busy)
                Button("上传 / 续传") { confirm=true }.studioAction(primary: true).disabled(!ready || busy || blocked)
                if busy { Button("停止") { session?.cancel(); status="正在等待安全停止…" } }
                Spacer()
                Text(detail).font(.caption.monospacedDigit())
            }
            ProgressView(value:progress)
            Text(status).textSelection(.enabled)
            Text("写入前请备份专用分区。断电或中止可能留下不完整资源包，重新上传并校验通过后再使用。")
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
        }.padding(28).frame(minWidth:860,minHeight:620)
        .onAppear { scan() }
        .onChange(of:path) { reset() }
        .onChange(of:baud) { reset() }
        .onDisappear { session?.cancel() }
        .onReceive(Timer.publish(every:2,on:.main,in:.common).autoconnect()) { _ in
            if !busy && !confirm { scan() }
        }
        .confirmationDialog("确认更新专用 Flash 分区？",isPresented:$confirm) {
            Button("确认擦写变化扇区",role:.destructive) { if ready && !blocked { start(2) } }
        } message: {
            Text("\(path) · \(filename)\n[\(hex(partition.base)), \(hex(partition.base+UInt32(rounded))))\n变化扇区将整块擦除，包括末扇区内超出文件的字节。")
        }
    }
    private var map:some View {
        VStack(alignment:.leading) {
            GeometryReader { g in
                let unit=g.size.width/8388608
                ZStack(alignment:.leading) {
                    Rectangle().fill(Color.gray.opacity(0.18))
                    Rectangle().fill(Color.gray.opacity(0.6)).frame(width:unit*2097152)
                    Rectangle().fill(Color.accentColor.opacity(0.35)).frame(width:unit*CGFloat(partition.span))
                        .offset(x:unit*CGFloat(partition.base))
                    if ready {
                        Rectangle().fill(Color.orange).frame(width:max(1,unit*CGFloat(rounded)))
                            .offset(x:unit*CGFloat(partition.base))
                    }
                }.clipShape(RoundedRectangle(cornerRadius:5))
            }.frame(height:22)
            HStack { Text("灰色 · 前 2 MiB 保留");Spacer();Text("蓝色 · 设备分区");Spacer();Text("橙色 · 本次涉及范围") }
                .font(.caption)
        }
    }
    private func reset() {
        partition=LinkSession.Partition();progress=0;detail="";status="请读取设备分区"
    }
    private func scan() {
        let names=(try? FileManager.default.contentsOfDirectory(atPath:"/dev")) ?? []
        let found=names.filter { $0.hasPrefix("cu.") && !$0.lowercased().contains("bluetooth") }.sorted().map { "/dev/"+$0 }
        if found != paths { paths=found }
        if !path.isEmpty && !found.contains(path) { path="" }
    }
    private func choose() {
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.data]
        guard panel.runModal() == .OK,let url=panel.url else {return}
        file=Data();filename="";declared=nil;detail="";progress=0
        do {
            let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
            guard (32...6291456).contains(size) else {throw PackError.capacity}
            let data=try Data(contentsOf:url)
            guard data.count==size else {throw PackError.invalid}
            try Pack.verify(data)
            let meta=url.deletingPathExtension().appendingPathExtension("json")
            if FileManager.default.fileExists(atPath:meta.path) {
                let m=try JSONDecoder().decode(PackManifest.self,from:Data(contentsOf:meta))
                try StudioProject.validateCompanion(m,data:data)
                declared=m.baseAddress
            }
            file=data;filename=url.lastPathComponent;status="本地资源校验通过"
        } catch {status=error.localizedDescription}
    }
    private func receiver() {
        let p=NSOpenPanel()
        p.canChooseDirectories=true;p.canChooseFiles=false;p.canCreateDirectories=true
        guard p.runModal() == .OK,let folder=p.url else{return}
        do {
            let target=folder.appendingPathComponent("Receiver-"+UUID().uuidString)
            try StudioProject.exportReceiver(to:target)
            NSWorkspace.shared.activateFileViewerSelecting([target])
        } catch {status=error.localizedDescription}
    }
    private func start(_ mode:Int32) {
        guard !busy,!path.isEmpty,mode==0 || ready,mode != 2 || !blocked else{return}
        let id=UUID(), begin=Date()
        operation=id
        let job=LinkSession { done,total,skipped,retries in
            DispatchQueue.main.async {
                guard operation==id else { return }
                progress=Double(done)/Double(total)
                let rate=Double(done)/max(0.01,Date().timeIntervalSince(begin))/1024
                detail=String(format:"处理 %.1f KiB/s · 已匹配 %u B · 重试 %u",rate,skipped,retries)
            }
        }
        session=job;progress=0;detail="";status="正在通信…"
        let source=file,device=path,speed=baud,range=partition
        Task { @MainActor in
            defer {session=nil}
            do {
                let result=try await Task.detached(priority:.userInitiated) {
                    try job.run(path:device,baud:speed,mode:mode,data:source,expected:range)
                }.value
                partition=result
                status=mode==0 ? "已确认设备分区" : (mode==1 ? "回读与本地文件逐字节一致" : "上传完成，全部扇区比对通过")
            } catch {
                if mode==0 || (error as? LinkSession.Failure)?.code == -5 {partition=LinkSession.Partition()}
                status=error.localizedDescription
            }
        }
    }
}
#endif
