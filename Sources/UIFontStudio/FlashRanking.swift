#if os(macOS)
import SwiftUI
import UIResourceCore

struct FlashRanking: View {
    let report: FlashReport
    let compact: Bool
    @State private var query = ""
    @State private var group = ""
    @State private var order: FlashOrder

    init(report:FlashReport,compact:Bool) {
        self.report = report
        self.compact = compact
        _order = State(initialValue:compact ? .stored : .original)
    }

    var body: some View {
        let items = report.ranked(group:group,query:query,order:order)
        let total = items.reduce(0) { $0 + (compact ? $1.storedBytes : $1.rawBytes) }
        VStack(alignment:.leading,spacing:7) {
            HStack {
                TextField("搜索名称、ID 或编码",text:$query)
                Picker("类别",selection:$group) {
                    Text("全部类别").tag("")
                    ForEach(report.groups) { item in Text(item.id).tag(item.id) }
                }.labelsHidden().frame(width:120)
                Picker("降序排列",selection:$order) {
                    ForEach(FlashOrder.allCases,id:\.self) { item in Text(item.rawValue).tag(item) }
                }.labelsHidden().frame(width:134)
            }
            HStack {
                Text("\(items.count) 项 · 当前布局合计 \(total.formatted()) B，不含包头和索引")
                Spacer()
                Text("按\(order.rawValue)降序")
            }.font(.caption).foregroundStyle(.secondary)
            HStack {
                Text("名称 / ID")
                Spacer()
                Text(compact ? "UIF2 地址" : "UIF1 地址").frame(width:92,alignment:.trailing)
                Text("UIF1").frame(width:105,alignment:.trailing)
                Text("UIF2").frame(width:105,alignment:.trailing)
                Text("节省").frame(width:105,alignment:.trailing)
            }.font(.caption).foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(spacing:6) {
                    if items.isEmpty { Text("没有匹配的资源").foregroundStyle(.secondary) }
                    ForEach(items) { item in
                        Divider()
                        resourceRow(item)
                    }
                }
            }.id([group,query,order.rawValue])
        }
        .onChange(of:compact) { order = compact ? .stored : .original }
    }

    private func resourceRow(_ item:FlashResource) -> some View {
        HStack {
            VStack(alignment:.leading,spacing:2) {
                Text(item.entry.name).lineLimit(1).truncationMode(.middle).help(item.entry.name)
                Text("\(item.idHex) · \(item.entry.width)×\(item.entry.height) · \(item.codec)")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                if let owner = item.entry.sharedWith {
                    Text(String(format:"UIF2 共用 0x%08X",owner)).font(.caption).foregroundStyle(.pink)
                }
            }
            Spacer()
            Text(item.address(compact:compact)).font(.caption.monospaced()).frame(width:92,alignment:.trailing)
            amount(item.rawBytes).foregroundStyle(compact ? Color.secondary : Color.primary)
            amount(item.storedBytes).foregroundStyle(compact ? Color.primary : Color.secondary)
            amount(item.savedBytes)
        }.textSelection(.enabled)
    }

    private func amount(_ n:Int) -> some View {
        Text(n.formatted()+" B").monospacedDigit().frame(width:105,alignment:.trailing)
    }
}
#endif
