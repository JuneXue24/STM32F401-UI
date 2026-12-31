#if os(macOS)
import SwiftUI
import UIResourceCore

struct BoardFlowView: View {
    let pages: [BoardFlow]
    let open: (UInt32) -> Void
    @State private var problemsOnly = false

    private func path(_ steps: [BoardFlow.Edge]?) -> String {
        guard let steps else { return "无路径" }
        return steps.isEmpty ? "首页" : steps.map(\.trigger).joined(separator:" → ")
    }

    private func link(_ edge: BoardFlow.Edge) -> some View {
        HStack(spacing:8) {
            Text(edge.trigger).font(.callout.bold())
                .foregroundStyle(edge.connected ? Color.pink : .orange)
                .frame(width:92).padding(.vertical,4)
                .background(.pink.opacity(0.09),in:Capsule())
            Text(edge.binding.label).lineLimit(1).frame(width:84,alignment:.leading)
            Image(systemName:"arrow.right").foregroundStyle(.secondary)
            if let destination = pages.first(where:{ $0.id == edge.binding.target }) {
                Button(destination.title) { open(destination.id) }.buttonStyle(.plain)
                    .lineLimit(1).help("打开目标页 · " + destination.title)
            } else {
                Text("未连接").foregroundStyle(.orange)
            }
            Spacer(minLength:0)
            if let mask = edge.mask {
                Text(String(format:"0x%04X",mask)).font(.caption.monospaced()).foregroundStyle(.secondary)
                    .help("CY8CMBR3116 · BUTTON_STA")
            }
        }
    }

    private func card(_ node: BoardFlow) -> some View {
        VStack(alignment:.leading,spacing:8) {
            HStack(spacing:14) {
                Button { open(node.id) } label: {
                    HStack {
                        Image(systemName:node.id == pages.first?.id ? "house.fill" : "rectangle.on.rectangle")
                        Text(node.title).bold().lineLimit(1)
                        Spacer(minLength:0)
                        Image(systemName:"chevron.right").font(.caption)
                    }.frame(width:142).padding(10).background(.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:10))
                }.buttonStyle(.plain).help("编辑按键 · " + node.title)
                VStack(alignment:.leading,spacing:6) {
                    ForEach(node.edges) { link($0) }
                    if node.edges.isEmpty { Text("无可见交互控件").foregroundStyle(.secondary) }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
            if node.id != pages.first?.id {
                HStack(spacing:16) {
                    Text("从首页  " + path(node.fromHome)).foregroundStyle(node.fromHome == nil ? Color.orange : .secondary)
                    Text("回首页  " + path(node.toHome)).foregroundStyle(node.toHome == nil ? Color.orange : .secondary)
                }.font(.caption).fixedSize(horizontal:false,vertical:true)
            }
        }.padding(12).background(.primary.opacity(0.04),in:RoundedRectangle(cornerRadius:14))
    }

    var body: some View {
        let visible = pages.filter { !problemsOnly || $0.issueCount > 0 }
        VStack(spacing:10) {
            HStack {
                Text("\(pages.count) 页").bold()
                Text("首页不可达 \(pages.filter { $0.fromHome == nil }.count)")
                Text("无法返回 \(pages.filter { $0.toHome == nil }.count)")
                Text("未绑定或未连接 \(pages.flatMap(\.edges).filter { !$0.connected }.count)")
                Spacer()
                Toggle("仅看问题",isOn:$problemsOnly).toggleStyle(.switch).controlSize(.small)
            }.font(.callout)
            ScrollView {
                LazyVStack(spacing:10) {
                    ForEach(visible) { card($0) }
                    if visible.isEmpty {
                        Label("所有页面均可往返，按键与目标已连接",systemImage:"checkmark.circle.fill")
                            .foregroundStyle(.green).padding(.top,80)
                    }
                }
            }
            Text("点击页面进入模拟。路径按最少页面跳转计算，六位验证需业务回调通过。").font(.caption).foregroundStyle(.secondary)
        }
    }
}
#endif
