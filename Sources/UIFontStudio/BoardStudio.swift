#if os(macOS)
import SwiftUI
import UIResourceCore

private extension View {
    func boardPanel() -> some View {
        let shape = RoundedRectangle(cornerRadius:14,style:.continuous)
        return background(Color.primary.opacity(0.045),in:shape)
            .overlay(shape.stroke(Color.primary.opacity(0.09)).allowsHitTesting(false))
    }
}

struct BoardStudio: View {
    @Binding var project: StudioProject
    @State private var draft: StudioProject
    @State private var session = ControlSession()
    @State private var tab = 0
    @State private var trace = BoardTrace()
    @State private var history = BoardWiringHistory()
    @State private var wiringPage: UInt32?
    @State private var wiringSelection: BoardSource?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var values = PreviewValues()
    @State private var activity = UUID()
    @State private var remaining = 0
    @State private var approved = false
    @State private var changed = false
    @Environment(\.dismiss) private var dismiss

    init(project: Binding<StudioProject>) {
        _project = project
        _draft = State(initialValue:project.wrappedValue)
    }

    private func visit(_ id: UInt32) {
        activity = UUID()
        trace.visit(id,project:&draft,session:&session,values:values)
    }

    private func edit(_ index: Int, _ update: (inout PanelControl) -> Void) {
        guard !draft.page.layers[index].isLocked,
              var control = draft.page.layers[index].control else { return }
        update(&control)
        history = BoardWiringHistory()
        draft.page.layers[index].control = control
        session = ControlSession()
        changed = true
    }

    private func route(_ item: SmartLockKey, exclusive: Bool) -> some View {
        let i = item.binding.slot - 1
        let layer = draft.page.layers[i]
        let fixed = layer.control?.boardKey
        return VStack(alignment:.leading,spacing:7) {
            HStack {
                Text(item.binding.label).bold().lineLimit(1)
                if layer.isLocked { Image(systemName:"lock.fill") }
                Spacer()
                Text(item.description).foregroundStyle(item.key == nil ? Color.orange : Color.pink)
            }
            HStack {
                if exclusive {
                    Text(item.key == nil ? "键盘独占" : "六位确认").frame(width:90)
                } else {
                    Picker("按键",selection:Binding(get:{ fixed ?? "auto" },set:{ key in
                        edit(i) { $0.boardKey = key == "auto" ? nil : key }
                    })) {
                        Text("自动").tag("auto")
                        Text("不分配").tag("")
                        ForEach(SmartLockKey.buttons,id:\.self) { key in
                            Text("按键 " + key).tag(key)
                                .disabled(draft.page.layers.enumerated().contains {
                                    $0.offset != i && $0.element.visible && $0.element.control?.boardKey == key
                                })
                        }
                    }.labelsHidden().frame(width:94)
                }
                Image(systemName:"arrow.right").foregroundStyle(.secondary)
                Picker("目标页",selection:Binding(get:{ item.binding.target ?? 0 },set:{ id in
                    edit(i) { $0.target = id == 0 ? nil : id }
                })) {
                    Text("未连接").tag(UInt32(0))
                    ForEach(draft.sheets) { page in Text(page.title).tag(page.id) }
                }.labelsHidden().frame(maxWidth:.infinity)
            }.disabled(layer.isLocked)
            if !exclusive, let fixed, !fixed.isEmpty, item.key == nil {
                Text("按键冲突，请重新选择").foregroundStyle(.orange)
            }
        }.padding(12).boardPanel()
    }

    private func routes(_ keys: [SmartLockKey]) -> some View {
        let exclusive = keys.contains { $0.key == "keypad" }
        return VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("页面跳转").font(.headline)
                Spacer()
                Button("回到首页") { visit(draft.sheets[0].id) }
            }
            Picker("当前页",selection:Binding(get:{ draft.active },set:visit)) {
                ForEach(draft.sheets) { page in Text(page.title).tag(page.id) }
            }
            ScrollView {
                VStack(alignment:.leading,spacing:0) {
                    Label(draft.title,systemImage:"rectangle.on.rectangle").bold().lineLimit(1)
                    ForEach(keys,id:\.binding.action) { item in
                        HStack(spacing:0) {
                            Path { path in
                                path.move(to:CGPoint(x:10,y:0))
                                path.addLine(to:CGPoint(x:10,y:46))
                                path.addLine(to:CGPoint(x:26,y:46))
                                if item.binding.action != keys.last?.binding.action {
                                    path.move(to:CGPoint(x:10,y:46))
                                    path.addLine(to:CGPoint(x:10,y:92))
                                }
                            }.stroke(Color.secondary.opacity(0.45),lineWidth:1).frame(width:26,height:92)
                            route(item,exclusive:exclusive)
                        }
                    }
                    if keys.isEmpty { Text("此页没有可见的跳转按钮或键盘").padding(.vertical) }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
            Divider()
            Picker("空闲回首页",selection:Binding(get:{ draft.homeDelay },set:{ delay in
                if draft.setHomeDelay(delay) { activity = UUID(); changed = true }
            })) {
                ForEach(StudioProject.homeDelays,id:\.self) { delay in
                    Text(delay == 0 ? "关闭" : "\(delay) 秒").tag(delay)
                }
            }
            if draft.page.fields[0].enabled {
                HStack {
                    Stepper("时 \(values.hour)",value:$values.hour,in:0...23)
                    Stepper("分 \(values.minute)",value:$values.minute,in:0...59)
                }.monospacedDigit()
            }
            if draft.page.fields[1].enabled {
                Stepper("电量 \(values.battery)%",value:$values.battery,in:0...100)
            }
            Text(exclusive ? "数字键盘独占本页。* 删除，# 确认。" : "手动绑定优先，自动分配使用剩余按键。")
                .font(.callout).foregroundStyle(.secondary)
        }.frame(width:342)
    }

    private func simulator(_ keys: [SmartLockKey]) -> some View {
        VStack(spacing:10) {
            if let result = try? draft.page.preview(draft.assets,values:draft.previewValues(values),session:session) {
                ZStack {
                    Thumb(raster:result.image).frame(width:240,height:240).background(.black)
                        .id(draft.active).transition(.opacity)
                }.clipShape(RoundedRectangle(cornerRadius:10))
                    .animation(reduceMotion ? nil : .easeInOut(duration:0.18),value:draft.active)
            } else { Text("页面合成失败") }
            HStack {
                Text(session.message).lineLimit(1)
                if remaining > 0 { Text("\(remaining)s").monospacedDigit().foregroundStyle(.pink) }
            }.font(.callout)
            LazyVGrid(columns:Array(repeating:GridItem(.fixed(72)),count:3),spacing:6) {
                ForEach("123456789*0#".map(String.init),id:\.self) { key in
                    let mapped = keys.contains { $0.key == key || $0.key == "keypad" }
                    Button {
                        if mapped { activity = UUID() }
                        trace.press(key,approved:approved,project:&draft,session:&session,values:values)
                    } label: {
                        Text(key).font(.title3.monospacedDigit().bold()).frame(width:72,height:32)
                            .foregroundStyle(mapped ? Color.pink : Color.secondary)
                            .background(mapped ? Color.pink.opacity(0.14) : Color.primary.opacity(0.065),in:RoundedRectangle(cornerRadius:9))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
            Toggle("模拟验证通过",isOn:$approved).toggleStyle(.switch).controlSize(.small)
        }.padding(14).frame(width:290).boardPanel()
    }

    var body: some View {
        let keys = draft.smartLockKeys.filter { $0.binding.page == draft.active }
        VStack(spacing:14) {
            HStack {
                Text("门锁模拟器").font(.title2.bold())
                Spacer()
                Picker("视图",selection:$tab) {
                    Text("按键模拟").tag(0)
                    Text("全局流程").tag(1)
                    Text("业务事件").tag(2)
                    Text("连线").tag(3)
                    Text("调试").tag(4)
                }.labelsHidden().pickerStyle(.segmented).frame(width:380)
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("应用") {
                    draft.selectPage(project.active)
                    project = draft
                    dismiss()
                }.buttonStyle(.borderedProminent).disabled(!changed)
            }
            if tab == 4 {
                BoardTraceView(trace:$trace,project:draft,inject:{ fault in
                    trace.fault(fault,project:draft,session:&session,values:values)
                }) { tab = 0 }
            } else if tab == 3 {
                BoardWiringView(draft:$draft,changed:$changed,page:$wiringPage,
                                selection:$wiringSelection,history:$history) { id in
                    visit(id)
                    tab = 0
                }
            } else if tab == 2 {
                BoardEventsView(draft:$draft,session:$session,trace:$trace,values:values,changed:Binding(get:{ changed },set:{ value in
                    history = BoardWiringHistory()
                    changed = value
                })) { tab = 0 }
            } else if tab == 1 {
                BoardFlowView(pages:draft.boardFlow) { id in
                    visit(id)
                    tab = 0
                }
            } else {
                HStack(spacing:20) { routes(keys); simulator(keys) }
                    .task(id:activity) {
                        remaining = 0
                        guard draft.active != draft.sheets[0].id, draft.homeDelay > 0 else { return }
                        let token = activity
                        let deadline = ContinuousClock.now.advanced(by:.seconds(draft.homeDelay))
                        while !Task.isCancelled && token == activity {
                            let delta = ContinuousClock.now.duration(to:deadline)
                            if delta <= .zero {
                                trace.visit(draft.sheets[0].id,automatic:true,project:&draft,session:&session,values:values)
                                remaining = 0
                                return
                            }
                            remaining = Int(delta.components.seconds) + (delta.components.attoseconds > 0 ? 1 : 0)
                            do { try await Task.sleep(for:min(delta,.seconds(1))) } catch { return }
                        }
                    }
                Text("仅模拟单次按键和页面跳转，不记录密码，不连接设备。验证开关不会导出。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.padding(20).frame(width:704,height:630)
    }
}
#endif
