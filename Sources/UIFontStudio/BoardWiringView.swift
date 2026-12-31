#if os(macOS)
import SwiftUI
import UIResourceCore

struct BoardWiringView: View {
    @Binding var draft: StudioProject
    @Binding var changed: Bool
    @Binding var page: UInt32?
    @Binding var selection: BoardSource?
    @Binding var history: BoardWiringHistory
    let preview: (UInt32) -> Void
    @GestureState private var drag: CGPoint?
    private let pitch: CGFloat = 43
    private let width: CGFloat = 646
    private let node: CGFloat = 212
    private var color: Color { page == nil ? .teal : .pink }
    private func y(_ i: Int) -> CGFloat { (CGFloat(i)+0.5)*pitch }
    private func destination(_ point: CGPoint?) -> UInt32? {
        guard let point, point.x >= width-node-8, point.x <= width, point.y >= 0 else { return nil }
        let i = Int(point.y/pitch)
        guard draft.sheets.indices.contains(i), abs(y(i)-point.y) <= 19 else { return nil }
        return draft.sheets[i].id
    }

    private func link(_ wire: BoardWire, _ target: UInt32?) {
        if history.apply(wire,to:target,in:&draft) { changed = true }
    }

    private func replay(_ redo: Bool) {
        guard let source = history.replay(redo:redo,in:&draft) else { return }
        switch source {
        case .event: page = nil
        case .control(let id,_): page = id
        }
        selection = source
        changed = true
    }

    private func lines(_ wires: [BoardWire], _ active: BoardWire?) -> some View {
        Canvas { context,_ in
            for i in wires.indices {
                let wire = wires[i]
                let highlighted = active?.id == wire.id
                let end: CGPoint
                if highlighted, let drag { end = drag }
                else if let j = draft.sheets.firstIndex(where:{ $0.id == wire.target }) {
                    end = CGPoint(x:width-node,y:y(j))
                } else { continue }
                let start = CGPoint(x:node,y:y(i))
                var path = Path()
                path.move(to:start)
                path.addCurve(to:end,control1:CGPoint(x:start.x+100,y:start.y),
                              control2:CGPoint(x:end.x-100,y:end.y))
                let ink = wire.assigned ? color : Color.orange
                context.stroke(path,with:.color(ink.opacity(highlighted ? 1 : 0.43)),
                               style:StrokeStyle(lineWidth:highlighted ? 3 : 1.6,dash:wire.assigned ? [] : [5,4]))
            }
        }.allowsHitTesting(false)
    }

    private func source(_ wire: BoardWire, selected: Bool) -> some View {
        Button { selection = wire.id } label: {
            HStack(spacing:6) {
                Text(wire.title).fontWeight(.medium).lineLimit(1)
                Spacer(minLength:2)
                Text(wire.detail).font(.caption).foregroundStyle(wire.assigned ? Color.secondary : .orange)
                if wire.locked { Image(systemName:"lock.fill").font(.caption) }
            }.padding(.horizontal,12).frame(width:node,height:36)
                .background(selected ? color.opacity(0.15) : Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:10))
                .overlay(alignment:.trailing) {
                    Circle().fill(wire.target == nil ? Color.secondary : color).frame(width:10,height:10).offset(x:5)
                }
        }.buttonStyle(.plain)
            .simultaneousGesture(DragGesture(minimumDistance:4,coordinateSpace:.named("wiring"))
                .updating($drag) { value,state,_ in if !wire.locked { state = value.location } }
                .onChanged { _ in selection = wire.id }
                .onEnded { value in
                    if let id = destination(value.location) { link(wire,id) }
                })
            .help(wire.locked ? "请先解锁图层" : "拖到目标页或点击选中")
    }

    private func graph(_ wires: [BoardWire], _ active: BoardWire?) -> some View {
        ScrollView {
            ZStack(alignment:.topLeading) {
                lines(wires,active)
                if wires.isEmpty { Text("此页没有可见按钮或键盘").foregroundStyle(.secondary).padding(8) }
                ForEach(wires.indices,id:\.self) { i in
                    source(wires[i],selected:wires[i].id == active?.id)
                        .position(x:node/2,y:y(i))
                }
                ForEach(draft.sheets.indices,id:\.self) { i in
                    let sheet = draft.sheets[i]
                    let lit = sheet.id == (destination(drag) ?? active?.target)
                    Button {
                        if let active { link(active,sheet.id) }
                    } label: {
                        HStack {
                            Image(systemName:i == 0 ? "house.fill" : "rectangle.on.rectangle")
                            Text(sheet.title).lineLimit(1)
                            Spacer()
                            Text("\(i+1)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }.padding(.horizontal,12).frame(width:node,height:36)
                            .background(lit ? color.opacity(0.16) : Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:10))
                            .overlay(alignment:.leading) {
                                Circle().fill(lit ? color : Color.secondary).frame(width:10,height:10).offset(x:-5)
                            }
                    }.buttonStyle(.plain).disabled(active?.locked != false)
                        .position(x:width-node/2,y:y(i)).help(sheet.title)
                }
            }.frame(width:width,height:CGFloat(max(wires.count,draft.sheets.count))*pitch)
                .coordinateSpace(name:"wiring")
        }.id(page)
    }

    var body: some View {
        let wires = draft.boardWires(page:page)
        let active = wires.first { $0.id == selection } ?? wires.first
        HStack {
            Picker("来源",selection:Binding(get:{ page },set:{ page = $0; selection = nil })) {
                Text("全局业务事件").tag(UInt32?.none)
                ForEach(draft.sheets) { sheet in Text("按键 · " + sheet.title).tag(Optional(sheet.id)) }
            }.frame(width:232)
            Button { replay(false) } label: { Image(systemName:"arrow.uturn.backward") }.disabled(!history.canUndo).help("撤销连线")
            Button { replay(true) } label: { Image(systemName:"arrow.uturn.forward") }.disabled(!history.canRedo).help("重做连线")
            Spacer()
            Text("目标页面 · \(draft.sheets.count)").foregroundStyle(.secondary)
        }
        graph(wires,active)
        HStack {
            if let active {
                let name = draft.sheets.first { $0.id == active.target }?.title ?? "未连接"
                Text(active.title + " → " + name).lineLimit(1).font(.callout.bold())
                Spacer()
                Button("断开") { link(active,nil) }.disabled(active.locked || active.target == nil)
                Button("试走") {
                    if case let .control(id,_) = active.id { preview(id) }
                    else if let id = active.target { preview(id) }
                }.disabled(active.target == nil)
            }
        }
        Text("从左侧拖到目标页，或依次点选两端。橙色虚线表示未分配实体键。应用后写入工程。")
            .font(.caption).foregroundStyle(.secondary)
    }
}
#endif
