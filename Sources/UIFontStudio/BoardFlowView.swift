#if os(macOS)
import SwiftUI
import UIResourceCore

struct BoardFlowView: View {
    let pages: [BoardFlow]
    let open: (UInt32) -> Void
    @State private var scope = 0
    @State private var problemsOnly = false

    private func eventPath(_ route: BoardFlow.EventPath) -> String {
        ([route.title] + route.keys.map(\.trigger)).joined(separator:" → ")
    }

    private func missingEntry(_ page: BoardFlow) -> Bool {
        scope == 1 ? page.fromHome == nil : page.unreachable
    }

    private func missingExit(_ page: BoardFlow) -> Bool {
        scope == 1 ? page.toHome == nil : page.needsExit
    }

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
            if scope != 1 && !node.incomingEvents.isEmpty {
                HStack {
                    Image(systemName:"bolt.fill").foregroundStyle(.teal)
                    ScrollView(.horizontal,showsIndicators:false) {
                        HStack(spacing:6) {
                            ForEach(node.incomingEvents,id:\.symbol) { event in
                                Button { open(event.destination) } label: {
                                    Text(event.title).font(.caption.bold()).padding(.horizontal,9).padding(.vertical,4)
                                        .background(.teal.opacity(0.14),in:Capsule())
                                }.buttonStyle(.plain).help(event.symbol)
                            }
                        }
                    }
                }
            }
            if node.id != pages.first?.id {
                VStack(alignment:.leading,spacing:4) {
                    HStack(spacing:18) {
                        if scope != 1, let route = node.viaEvent {
                            Button("事件进入  " + eventPath(route)) { open(route.destination) }
                                .buttonStyle(.plain).foregroundStyle(.teal)
                                .help("从事件目标页开始按键模拟")
                        } else {
                            Text("从首页  " + path(node.fromHome))
                                .foregroundStyle(missingEntry(node) ? Color.orange : .secondary)
                        }
                        if node.toHome != nil || scope == 1 {
                            Text("回首页  " + path(node.toHome))
                                .foregroundStyle(node.toHome == nil ? Color.orange : .secondary)
                        }
                        if scope != 1, let delay = node.automaticReturnSeconds {
                            Label("空闲 \(delay) 秒返回",systemImage:"timer").foregroundStyle(.secondary)
                        }
                    }
                    if scope != 1 && node.needsExit {
                        if let route = node.returnViaEvent {
                            Text("返回依赖外部事件  " + eventPath(route)).foregroundStyle(.orange)
                        } else {
                            Text("没有返回路径，建议绑定返回键或启用空闲返回").foregroundStyle(.orange)
                        }
                    }
                }.font(.caption).fixedSize(horizontal:false,vertical:true)
            }
        }.padding(12).background(.primary.opacity(0.04),in:RoundedRectangle(cornerRadius:14))
    }

    var body: some View {
        let subset = pages.filter { scope != 2 || $0.requiresEvent }
        let visible = subset.filter { !problemsOnly || (scope == 1 ? $0.issueCount : $0.combinedIssueCount) > 0 }
        VStack(spacing:10) {
            HStack {
                Picker("检查范围",selection:$scope) {
                    Text("综合").tag(0)
                    Text("仅按键").tag(1)
                    Text("依赖事件 \(pages.filter(\.requiresEvent).count)").tag(2)
                }.labelsHidden().pickerStyle(.segmented).frame(width:290)
                Spacer()
                Toggle("仅看问题",isOn:$problemsOnly).toggleStyle(.switch).controlSize(.small)
            }
            HStack(spacing:18) {
                Text("\(subset.count) 页").bold()
                Text("无法进入 \(subset.filter(missingEntry).count)")
                Text("缺少返回方式 \(subset.filter(missingExit).count)")
                Text("按键或目标缺失 \(subset.flatMap(\.edges).filter { !$0.connected }.count)")
                Spacer()
            }.font(.callout)
            ScrollView {
                LazyVStack(spacing:10) {
                    ForEach(visible) { card($0) }
                    if visible.isEmpty {
                        Text(subset.isEmpty ? "没有依赖事件进入的页面" : "当前范围未发现问题")
                            .foregroundStyle(.secondary).padding(.top,80)
                    }
                }
            }.id(scope)
            Text(scope == 1 ? "仅检查实体按键。六位确认需验证通过。" : "点击事件从目标页试走。外部事件未必发生，只有事件能返回时仍提示风险。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
#endif
