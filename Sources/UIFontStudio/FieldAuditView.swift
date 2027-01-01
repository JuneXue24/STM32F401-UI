#if os(macOS)
import SwiftUI
import UIResourceCore

struct FieldAuditView: View {
    @Binding var project: StudioProject
    let values: PreviewValues
    let exportReview: Bool
    let proceed: () -> Void
    let locate: (UInt32,Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var issuesOnly = true
    @State private var applied = 0

    private func row(_ item: FieldReview) -> some View {
        let box = item.field
        let pass = item.messages.isEmpty
        let symbol = pass ? "checkmark.circle.fill" : item.expansion == nil ? "exclamationmark.triangle.fill" : "arrow.up.left.and.arrow.down.right"
        return HStack(spacing:12) {
            Image(systemName:symbol).foregroundStyle(pass ? Color.green : item.expansion == nil ? .orange : .pink)
                .frame(width:22)
            VStack(alignment:.leading,spacing:5) {
                Text(item.title).font(.headline).lineLimit(1).help(item.title)
                Text("\(LiveField.titles[item.slot]) · \(box.width)×\(box.height) px").font(.caption).foregroundStyle(.secondary)
            }.frame(width:155,alignment:.leading)
            VStack(alignment:.leading,spacing:4) {
                Text(pass ? "检查通过" : item.messages.joined(separator:"，")).fixedSize(horizontal:false,vertical:true)
                if let next = item.expansion {
                    Text("可扩展至 \(next.width)×\(next.height) px · X \(next.x)  Y \(next.y)")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("定位") { locate(item.pageID,item.slot); dismiss() }
        }.padding(.vertical,9).padding(.horizontal,12)
    }

    var body: some View {
        let report = project.auditFields(values:values)
        let visible = report.rows.filter { !issuesOnly || !$0.messages.isEmpty }
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text(exportReview ? "STM32 导出前检查" : "动态字段检查").font(.title2.bold())
                Spacer()
                Toggle("只看问题",isOn:$issuesOnly).toggleStyle(.switch).controlSize(.small)
            }
            Text("共 \(project.sheets.count) 页 · \(report.rows.count) 个已启用字段 · \(report.issueCount) 个字段需要处理")
                .foregroundStyle(.secondary)
            Group {
                if visible.isEmpty {
                    if report.rows.isEmpty {
                        ContentUnavailableView("尚未启用动态字段",systemImage:"text.cursor")
                    } else {
                        ContentUnavailableView("字段尺寸和重叠检查通过",systemImage:"checkmark.circle")
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing:0) {
                            ForEach(visible) { item in
                                row(item)
                                Divider()
                            }
                        }
                    }
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
                .background(.quaternary.opacity(0.45),in:RoundedRectangle(cornerRadius:14))
            Text("时间、电量和密码按完整范围检查，动态文本共用当前样例「\(values.label.prefix(16))」。仅检查默认字库和字段框，扩展后请复查底图和文字对比度。")
                .font(.caption).foregroundStyle(.secondary).lineLimit(3)
            HStack {
                if applied > 0 { Text("已扩展 \(applied) 个字段").foregroundStyle(.green) }
                Spacer()
                Button(exportReview ? "返回编辑" : "关闭") { dismiss() }.keyboardShortcut(.cancelAction)
                if exportReview {
                    Button(report.issueCount > 0 ? "保留问题并导出" : "继续导出") {
                        proceed()
                        dismiss()
                    }
                }
                if report.expansionCount > 0 {
                    Button("扩展 \(report.expansionCount) 个字段") {
                        applied = report.expansionCount
                        project = report.expandedProject
                    }.buttonStyle(.borderedProminent)
                }
            }
        }.padding(22).frame(width:680,height:480).tint(.pink)
    }
}
#endif
