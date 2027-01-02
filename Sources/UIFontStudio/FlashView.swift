#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import UIResourceCore

struct FlashButton: View {
    @Binding var project: StudioProject
    let scope: FlashScope
    var compact = true
    var delta = true
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Label("分析 Flash 占用",systemImage:"internaldrive")
        }.sheet(isPresented:$showing) {
            FlashView(project:$project,scope:scope,compact:compact,delta:delta)
        }
    }
}

struct FlashView: View {
    @Binding var project: StudioProject
    @State var scope: FlashScope
    @State var compact: Bool
    let delta: Bool
    @State private var report: FlashReport?
    @State private var failure = ""
    @State private var saveError = ""
    @State private var tab = 0
    @State private var start = ""
    @State private var end = ""
    @State private var regions = [FlashReservation]()
    @Environment(\.dismiss) private var dismiss

    init(project:Binding<StudioProject>,scope:FlashScope,compact:Bool,delta:Bool) {
        _project = project
        _scope = State(initialValue:scope)
        _compact = State(initialValue:compact)
        self.delta = delta
        _regions = State(initialValue:project.wrappedValue.flashReservations)
    }

    private var changed: Bool { Set(regions) != Set(project.flashReservations) }

    private func apply(base:Int? = nil) {
        do {
            var copy = project
            try copy.setFlashReservations(regions)
            if let base { copy.baseHex = String(format:"%06X",base) }
            project = copy
            dismiss()
        } catch { saveError = error.localizedDescription }
    }

    private var forced: Bool { scope == .runtime || scope == .movie }
    private func hex(_ n:Int) -> String { String(format:"0x%06X",n) }

    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Label("W25Q64",systemImage:"internaldrive.fill").font(.title.bold())
                Text("8 MiB").foregroundStyle(.secondary)
                Spacer()
                Picker("分析范围",selection:$scope) {
                    ForEach(FlashScope.allCases,id:\.self) { item in
                        Text(item.title).tag(item)
                    }
                }.labelsHidden().fixedSize()
                Picker("布局",selection:forced ? .constant(true) : $compact) {
                    Text("UIF1").tag(false)
                    Text("UIF2").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width:135).disabled(forced)
            }
            if let report, report.scope == scope.rawValue {
                overview(report)
                Picker("明细",selection:$tab) {
                    Text("资源分类").tag(0)
                    Text("占用排行").tag(4)
                    Text("字库").tag(1)
                    Text("重复资源").tag(2)
                    Text("地址冲突").tag(3)
                    Text("可用分区").tag(5)
                }.pickerStyle(.segmented).labelsHidden()
                if tab == 4 {
                    FlashRanking(report:report,compact:forced || compact).id(scope)
                } else {
                    ScrollView {
                        switch tab {
                        case 0: breakdown(report.groups)
                        case 1: breakdown(report.fonts)
                        case 2: shared(report)
                        case 5: candidates(report.layout(compact:forced || compact))
                        default: reservation(report.layout(compact:forced || compact))
                        }
                    }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
                }
            } else if !failure.isEmpty {
                ContentUnavailableView("无法分析",systemImage:"exclamationmark.triangle",description:Text(failure))
            } else {
                ProgressView("正在编译资源…").frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            HStack {
                Text(changed ? "更改待应用。含保留区时保存为 v16。" : "仅分析工程，不读取设备。其他区域占用未知。").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("保存 JSON") { if let report { save(report) } }
                    .disabled(report?.scope != scope.rawValue)
                if changed { Button("应用保留区") { apply() } }
                Button(changed ? "取消" : "完成") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }.padding(24).frame(width:740,height:580).tint(.pink)
        .task(id:scope) {
            let input = project, target = scope, partial = delta
            report = nil
            failure = ""
            do {
                let result = try await Task.detached(priority:.userInitiated) {
                    try input.flashReport(target,delta:partial)
                }.value
                if !Task.isCancelled { report = result }
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
        .alert("无法保存更改",isPresented:Binding(get:{ !saveError.isEmpty },set:{ if !$0 { saveError = "" } })) {
            Button("好") { saveError = "" }
        } message: { Text(saveError) }
    }

    private func save(_ report:FlashReport) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Flash-" + report.scope + ".json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try report.json(reservations:regions).write(to:url,options:.atomic) }
        catch { saveError = error.localizedDescription }
    }

    private func metric(_ title:String,_ value:String) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.semibold).monospacedDigit())
        }.frame(maxWidth:.infinity,alignment:.leading)
    }

    private func overview(_ r:FlashReport) -> some View {
        let layout = r.layout(compact:forced || compact)
        let overflow = layout.overflowBytes
        let ratio = 100.0 * Double(r.originalBytes-r.compressedBytes) / Double(r.originalBytes)
        return VStack(alignment:.leading,spacing:10) {
            HStack {
                metric("UIF1 原始包",r.originalBytes.formatted()+" B")
                metric("UIF2 压缩包",r.compressedBytes.formatted()+" B")
                metric("压缩节省",String(format:"%.1f%%",ratio))
                if overflow > 0 {
                    metric("超出芯片",overflow.formatted()+" B").foregroundStyle(.red)
                } else if regions.isEmpty {
                    metric("擦除区后空间",layout.remainingBytes.formatted()+" B")
                } else {
                    let capacity = FlashPlan.capacity(at:layout.base,avoiding:regions)
                    metric("当前连续容量",capacity.formatted()+" B")
                        .foregroundStyle(capacity < layout.bytes ? Color.red : Color.primary)
                }
            }
            GeometryReader { proxy in
                let scale = proxy.size.width / CGFloat(FlashReport.capacity)
                let x = CGFloat(layout.base)*scale
                ZStack(alignment:.leading) {
                    Rectangle().fill(.quaternary)
                    ForEach(1..<8,id:\.self) { i in
                        Rectangle().fill(.background).frame(width:1).offset(x:proxy.size.width*CGFloat(i)/8)
                    }
                    ForEach(regions,id:\.self) { item in
                        Rectangle().fill(.orange.opacity(0.8))
                            .frame(width:max(1,CGFloat(item.endExclusive-item.start)*scale),height:6)
                            .offset(x:min(CGFloat(item.start)*scale,proxy.size.width-1),y:7)
                    }
                    Rectangle().fill(overflow > 0 ? Color.red : Color.pink)
                        .frame(width:max(2,CGFloat(min(layout.eraseEndExclusive,FlashReport.capacity)-layout.base)*scale),
                               height:regions.isEmpty ? 22 : 14)
                        .offset(x:min(x,proxy.size.width-2),y:regions.isEmpty ? 0 : -4)
                }.frame(width:proxy.size.width,alignment:.leading).clipped()
            }.frame(height:22)
            HStack {
                if regions.isEmpty { Text("0") }
                else {
                    let conflicts = regions.filter { $0.start < layout.eraseEndExclusive && layout.base < $0.endExclusive }.count
                    Label("保留区 \(regions.count) · 冲突 \(conflicts)",systemImage:"square.fill")
                        .foregroundStyle(conflicts > 0 ? Color.red : Color.orange)
                }
                Spacer()
                Label("擦除区 " + hex(layout.base) + " – " + hex(layout.eraseEndExclusive-1),systemImage:"square.fill")
                    .foregroundStyle(overflow > 0 ? Color.red : Color.pink)
                Spacer()
                Text("8 MiB")
            }.font(.caption.monospacedDigit())
            Text("包尾 \(hex(layout.endExclusive-1))  ·  \(layout.pages) 页 × 256 B  ·  \(layout.sectors) 扇区 × 4 KiB  ·  末扇区余 \(layout.eraseEndExclusive-layout.endExclusive) B")
            Text("共 \(r.entries.count) 项，包头和索引 \(r.headerAndIndex) B。明细含对齐填充，共享数据只计入首项。")
                .foregroundStyle(.secondary)
        }.font(.callout).padding(14).background(.quaternary.opacity(0.4),in:RoundedRectangle(cornerRadius:14))
    }

    private func breakdown(_ groups:[FlashUsage]) -> some View {
        VStack(alignment:.leading,spacing:7) {
            row("类别","数量","UIF1","UIF2","共享项").foregroundStyle(.secondary)
            if groups.isEmpty { Text("此包没有字形资源。") }
            ForEach(groups) { item in
                Divider()
                row(item.id,item.count.formatted(),item.rawBytes.formatted()+" B",
                    item.storedBytes.formatted()+" B",item.sharedCount.formatted())
            }
        }
    }

    private func row(_ name:String,_ count:String,_ raw:String,_ stored:String,_ shared:String) -> some View {
        HStack {
            Text(name).lineLimit(1).help(name)
            Spacer()
            Text(count).frame(width:64,alignment:.trailing)
            Text(raw).frame(width:115,alignment:.trailing)
            Text(stored).frame(width:115,alignment:.trailing)
            Text(shared).frame(width:66,alignment:.trailing)
        }.font(.body.monospacedDigit())
    }

    private func shared(_ r:FlashReport) -> some View {
        let aliases = r.entries.filter { $0.sharedWith != nil }
        let saved = r.groups.reduce(0) { $0 + $1.sharedBytes }
        return LazyVStack(alignment:.leading,spacing:8) {
            Text("UIF2 复用 \(aliases.count) 项数据，节省 \(saved.formatted()) B。各项 ID 和索引均保留。")
            ForEach(aliases,id:\.id) { item in
                if let owner = item.sharedWith {
                    Divider()
                    HStack {
                        Text(item.name).lineLimit(1)
                        Spacer()
                        Text(hex(Int(item.id))+" → "+hex(Int(owner))).font(.callout.monospaced())
                    }
                }
            }
        }
    }

    private func candidates(_ layout:FlashLayout) -> some View {
        let gaps = FlashPlan.gaps(from:layout.base,avoiding:regions)
        let largest = gaps.map(\.sectors).max() ?? 0
        let fits = gaps.filter { $0.sectors >= layout.sectors }.count
        return VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("可容纳整包 \(fits) / \(gaps.count) 段").font(.headline)
                Spacer()
                Text("需要 \(layout.sectors) 个连续扇区 · 最长 \(largest) 个").monospacedDigit()
            }
            Text("从当前基址起排除保留区，按 4 KiB 对齐。选用后会更新工程基址并应用保留区，请同步固件地址。")
                .font(.caption).foregroundStyle(.secondary)
            if gaps.isEmpty {
                Label("没有可用的完整扇区，请检查基址和保留区。",systemImage:"exclamationmark.triangle")
            }
            ForEach(gaps,id:\.start) { gap in
                Divider()
                HStack(spacing:16) {
                    VStack(alignment:.leading,spacing:4) {
                        Text(hex(gap.start) + " – " + hex(gap.endExclusive-1)).font(.body.monospaced())
                        Text("\(gap.sectors) 个扇区 · " + gap.bytes.formatted() + " B")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if gap.sectors < layout.sectors {
                        Label("还差 \(layout.sectors-gap.sectors) 个扇区",systemImage:"minus.circle")
                            .foregroundStyle(.secondary)
                    } else {
                        Text("写入后可用 \(gap.sectors-layout.sectors) 个扇区")
                        if gap.start == layout.base {
                            Label("当前基址",systemImage:"checkmark.circle.fill").foregroundStyle(.green)
                        } else {
                            Button("选用此段") { apply(base:gap.start) }
                                .accessibilityLabel("选用基址 " + hex(gap.start))
                        }
                    }
                }
            }
        }.padding(.vertical,4)
    }

    private func reservation(_ layout:FlashLayout) -> some View {
        let draft = try? FlashReservation(start:start,end:end)
        let duplicate = draft.map { regions.contains($0) } ?? false
        let suggested = FlashPlan.firstFit(from:layout.base,bytes:layout.bytes,avoiding:regions)
        return VStack(alignment:.leading,spacing:9) {
            HStack {
                if let suggested {
                    if suggested == layout.base {
                        Label("当前布局未与保留区重叠",systemImage:"checkmark.circle")
                    } else {
                        Text("建议基址 " + hex(suggested)).monospacedDigit()
                        Spacer()
                        Button("应用新基址和保留区") { apply(base:suggested) }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    Text("从当前基址向后没有足够的连续扇区。").foregroundStyle(.red)
                }
            }
            Text("仅按当前包向后试排。基址全工程共用，变更后请同步固件。输入十六进制，结束地址不含在内。")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                TextField("起始地址，例如 0x020000",text:$start)
                TextField("结束地址，例如 0x200000",text:$end)
                Button("添加保留区") {
                    if let draft {
                        regions.append(draft)
                        regions.sort { $0.start < $1.start }
                        start = ""
                        end = ""
                    }
                }.disabled(draft == nil || duplicate || regions.count >= 64)
            }
            if regions.count >= 64 {
                Text("最多添加 64 个保留区。")
            } else if duplicate {
                Text("该范围已添加。")
            } else if let draft {
                conflictLabel(draft,layout)
            } else if !start.isEmpty || !end.isEmpty {
                Text("请填写有效地址，结束地址最大为 800000。").foregroundStyle(.orange)
            }
            ForEach(regions,id:\.self) { item in
                Divider()
                HStack {
                    Text(hex(item.start)+" – "+hex(item.endExclusive-1)).font(.callout.monospaced())
                    Spacer()
                    conflictLabel(item,layout)
                    Button("移除") { regions.removeAll { $0 == item } }
                }
            }
            Text("列表显示实际首末字节。应用后，若擦除区冲突将禁止导出和上传。")
                .font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }

    private func conflictLabel(_ item:FlashReservation,_ layout:FlashLayout) -> some View {
        HStack {
            if regions.contains(where:{ $0 != item && item.overlaps($0) }) {
                Text("保留区相交").foregroundStyle(.orange)
            }
            if let problem = try? layout.conflict(start:item.start,end:item.endExclusive) {
                Label(problem,systemImage:"exclamationmark.triangle.fill").foregroundStyle(.red)
            } else {
                Label("与包无重叠",systemImage:"checkmark.circle").foregroundStyle(.green)
            }
        }.font(.callout)
    }
}
#endif
