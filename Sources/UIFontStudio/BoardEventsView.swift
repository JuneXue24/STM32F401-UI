#if os(macOS)
import SwiftUI
import UIResourceCore

struct BoardEventsView: View {
    @Binding var draft: StudioProject
    @Binding var session: ControlSession
    @Binding var trace: BoardTrace
    let values: PreviewValues
    @Binding var changed: Bool
    let resume: () -> Void
    @State private var last: BoardEvent?

    private func icon(_ event: BoardEvent) -> String {
        switch event {
        case .fingerMatch,.fingerRejected: return "touchid"
        case .cardAccepted,.cardRejected: return "wave.3.right.circle"
        case .pinAccepted,.pinRejected: return "number.square"
        case .wifiOnline,.wifiOffline: return "wifi"
        case .voiceStarted,.voiceFinished: return "speaker.wave.2"
        }
    }

    private func row(_ event: BoardEvent) -> some View {
        HStack(spacing:8) {
            Image(systemName:icon(event)).frame(width:23).foregroundStyle(.pink)
            VStack(alignment:.leading,spacing:1) {
                Text(event.title).font(.callout.bold())
                Text(event.module).font(.caption2).foregroundStyle(.secondary)
            }.frame(width:88,alignment:.leading)
            Picker(event.title,selection:Binding(get:{ draft.eventTarget(event) ?? 0 },set:{ id in
                if draft.bindEvent(event,to:id == 0 ? nil : id) {
                    changed = true
                    last = nil
                }
            })) {
                Text("未绑定").tag(UInt32(0))
                ForEach(draft.sheets) { page in Text(page.title).tag(page.id) }
            }.labelsHidden().frame(maxWidth:.infinity).help(event.symbol)
            Button {
                if trace.event(event,project:&draft,session:&session,values:values) { last = event }
            } label: {
                Image(systemName:"play.fill").frame(width:18,height:18)
            }.buttonStyle(.bordered).tint(.pink)
                .disabled(draft.eventTarget(event) == nil)
                .help("模拟" + event.title).accessibilityLabel("模拟" + event.title)
        }.padding(.horizontal,8).frame(height:42)
            .background(last == event ? Color.pink.opacity(0.1) : Color.primary.opacity(0.04),
                        in:RoundedRectangle(cornerRadius:10))
    }

    var body: some View {
        HStack(spacing:20) {
            VStack(spacing:8) {
                HStack {
                    Text("事件与目标页").bold()
                    Spacer()
                    let count = BoardEvent.allCases.filter { draft.eventTarget($0) != nil }.count
                    Text("已绑定 \(count) / \(BoardEvent.allCases.count)").foregroundStyle(.secondary)
                }
                ScrollView {
                    VStack(spacing:5) {
                        ForEach(BoardEvent.allCases,id:\.rawValue) { row($0) }
                    }
                }
            }.frame(width:346)
            VStack(spacing:14) {
                Text(draft.title).font(.headline).lineLimit(1)
                if let result = try? draft.page.preview(draft.assets,values:draft.previewValues(),session:session) {
                    Thumb(raster:result.image).frame(width:240,height:240).background(.black)
                        .clipShape(RoundedRectangle(cornerRadius:10))
                } else { Text("页面合成失败") }
                if let last {
                    Text(last.title).bold()
                    Text(last.symbol).font(.caption.monospaced()).textSelection(.enabled)
                } else {
                    Text("选择目标页后，点播放键模拟事件").font(.callout)
                }
                Button("在此页继续按键模拟",action:resume).buttonStyle(.bordered)
            }.frame(width:286).padding(.vertical,20)
                .background(.primary.opacity(0.04),in:RoundedRectangle(cornerRadius:16))
        }
        Text("事件在所有页面生效。模拟仅切换画面，不操作硬件，不执行身份验证。")
            .font(.caption).foregroundStyle(.secondary)
    }
}
#endif
