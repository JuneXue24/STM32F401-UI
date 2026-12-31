#if os(macOS)
import SwiftUI
import UIResourceCore

struct BoardTraceView: View {
    @Binding var trace: BoardTrace
    let project: StudioProject
    let inject: (BoardFault) -> Void
    let resume: () -> Void
    @State private var position: Int?
    @State private var playing = false
    @State private var fault = BoardFault.touch

    private var index: Int { min(position ?? Int.max,max(0,trace.frames.count-1)) }
    private func name(_ id: UInt32) -> String {
        project.sheets.first { $0.id == id }?.title ?? "未知页"
    }
    private func seek(_ value: Int) {
        playing = false
        position = value
    }
    private func row(_ frame: BoardTrace.Frame, at i: Int) -> some View {
        Button { seek(i) } label: {
            HStack(spacing:10) {
                Image(systemName:frame.warning ? "exclamationmark.triangle.fill" : (frame.source == frame.destination ? "circle.fill" : "arrow.right.circle.fill"))
                    .foregroundStyle(frame.warning ? Color.orange : .teal).frame(width:18)
                VStack(alignment:.leading,spacing:3) {
                    Text(frame.title).font(.callout.bold())
                    Text(frame.source == frame.destination ? name(frame.destination) : name(frame.source) + " → " + name(frame.destination))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Text(String(format:"+%.1f s",frame.elapsed)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }.padding(10).background(index == i ? Color.pink.opacity(0.14) : Color.primary.opacity(0.04),in:RoundedRectangle(cornerRadius:10))
        }.buttonStyle(.plain).id(frame.id)
    }

    private var list: some View {
        VStack {
            HStack {
                Text("时间线").bold()
                Text("\(trace.frames.count) / \(BoardTrace.limit)").foregroundStyle(.secondary)
                Spacer()
                Button("清空") {
                    playing = false
                    position = nil
                    trace.clear()
                }.disabled(trace.frames.isEmpty)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing:5) {
                        ForEach(Array(trace.frames.enumerated()),id:\.element.id) { i,frame in
                            row(frame,at:i)
                        }
                    }
                }
                .onChange(of:trace.frames.isEmpty ? 0 : trace.frames[index].id,initial:true) { _,id in
                    if id > 0 { proxy.scrollTo(id,anchor:.center) }
                }
                .overlay {
                    if trace.frames.isEmpty {
                        ContentUnavailableView("还没有记录",systemImage:"waveform.path.ecg",
                            description:Text("试按按键、模拟业务事件或注入故障。"))
                    }
                }
            }
        }.frame(width:328)
    }

    @ViewBuilder private var player: some View {
        if !trace.frames.isEmpty {
            let frame = trace.frames[index]
            Text(name(frame.destination)).bold().lineLimit(1)
            if let image = try? frame.image(in:project) {
                Thumb(raster:image).frame(width:240,height:240).background(.black)
                    .clipShape(RoundedRectangle(cornerRadius:10))
            }
            Text("第 \(frame.id) 步 · \(frame.title) · 输入 \(frame.session.count) 位")
                .font(.callout).monospacedDigit()
            HStack {
                Button { seek(index-1) } label: { Image(systemName:"backward.end.fill") }.disabled(index == 0)
                Button {
                    if !playing && index == trace.frames.count-1 { position = 0 }
                    playing.toggle()
                } label: { Label(playing ? "暂停" : "回放",systemImage:playing ? "pause.fill" : "play.fill") }
                    .disabled(trace.frames.count < 2)
                Button { seek(index+1) } label: { Image(systemName:"forward.end.fill") }.disabled(index+1 >= trace.frames.count)
            }
        } else {
            Label("等待模拟操作",systemImage:"play.rectangle").foregroundStyle(.secondary)
        }
    }

    var body: some View {
        HStack(spacing:20) {
            list
            VStack(spacing:12) {
                Spacer()
                player
                Spacer()
                Divider()
                HStack {
                    Picker("故障",selection:$fault) {
                        ForEach(BoardFault.allCases,id:\.self) { item in Text(item.rawValue).tag(item) }
                    }.labelsHidden()
                    Button("注入") {
                        seekLive()
                        inject(fault)
                    }.disabled(playing)
                }
                Text("注入会清空当前输入，页面不变。").font(.caption).foregroundStyle(.secondary)
                Button("继续模拟 · " + project.title,action:resume).lineLimit(1)
            }.padding(12).frame(width:298).background(.primary.opacity(0.04),in:RoundedRectangle(cornerRadius:14))
        }
        .task(id:playing) {
            guard playing else { return }
            while index+1 < trace.frames.count {
                do { try await Task.sleep(for:.milliseconds(700)) } catch { return }
                guard playing, !Task.isCancelled else { return }
                position = index+1
            }
            playing = false
        }
        Text("按步骤回放，不改变当前模拟页。仅记录密码位数，关闭模拟器后清除。")
            .font(.caption).foregroundStyle(.secondary)
    }

    private func seekLive() {
        playing = false
        position = nil
    }
}
#endif
