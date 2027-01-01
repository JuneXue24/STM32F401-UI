#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import UIResourceCore

struct LabelSamplesView: View {
    @Binding var values: PreviewValues
    let assets: [Asset]
    let field: LiveField
    @State private var text: String
    @State private var error = ""
    @Environment(\.dismiss) private var dismiss

    init(values: Binding<PreviewValues>, assets: [Asset], field: LiveField) {
        _values = values
        self.assets = assets
        self.field = field
        _text = State(initialValue:values.wrappedValue.labels.joined(separator:"\n"))
    }

    private func readFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let file = try FileHandle(forReadingFrom:url)
            defer { try? file.close() }
            var copy = values
            try copy.loadLabels(file.read(upToCount:16385) ?? Data())
            text = copy.labels.joined(separator:"\n")
        } catch { self.error = error.localizedDescription }
    }

    private func saveFile() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "labels.txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try Data(text.utf8).write(to:url,options:.atomic) }
        catch { self.error = error.localizedDescription }
    }

    private func parsed() throws -> PreviewValues {
        var copy = values
        try copy.loadLabels(Data(text.utf8))
        return copy
    }

    private func result(_ item: FieldFit, index: Int) -> some View {
        let large = item.width > field.width || item.height > field.height
        let message = item.problem ?? "\(item.width)×\(item.height) px" + (large ? " · 放不下" : "")
        return HStack {
            Text("\(index+1)").foregroundStyle(.secondary).frame(width:24)
            Text(message).lineLimit(2)
            Spacer()
            Image(systemName:item.problem != nil || large ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(item.problem != nil || large ? Color.orange : .green)
        }.font(.callout.monospacedDigit()).padding(.vertical,3)
    }

    var body: some View {
        let input = Result { try parsed() }
        let list = try? input.get()
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text("动态文本样例").font(.title2.bold())
                Spacer()
                Button("导入 TXT",action:readFile)
                Button("保存 TXT",action:saveFile).disabled(list == nil)
            }
            Text("每行一条，跳过空行。最多 64 条，每条最多 16 个 Unicode 码点。").foregroundStyle(.secondary)
            HStack(alignment:.top,spacing:18) {
                TextEditor(text:$text).font(.body.monospaced()).padding(6)
                    .scrollContentBackground(.hidden).background(.quaternary,in:RoundedRectangle(cornerRadius:10))
                VStack(alignment:.leading,spacing:6) {
                    Text("当前字段框 · \(field.width)×\(field.height) px").font(.headline)
                    switch input {
                    case .failure(let problem):
                        Text(problem.localizedDescription).foregroundStyle(.orange)
                    case .success(let draft):
                        let sizes = draft.labelFits(assets:assets)
                        ScrollView {
                            LazyVStack {
                                ForEach(sizes.indices,id:\.self) { i in
                                    result(sizes[i],index:i)
                                }
                            }
                        }
                        let full = draft.fieldFit(3,assets:assets)
                        Text(full.problem == nil ? "共 \(sizes.count) 条 · 至少需要 \(full.width)×\(full.height) px" : "请检查有问题的样例")
                            .font(.callout.bold())
                    }
                }.frame(width:270,alignment:.leading)
            }
            HStack {
                Text("所有页面共用此列表。样例不会随工程保存。").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("应用样例") { if let list { values = list; dismiss() } }
                    .buttonStyle(.borderedProminent).disabled(list == nil)
            }
        }.padding(22).frame(width:660,height:428).tint(.pink)
            .alert("样例文件",isPresented:Binding(get:{ !error.isEmpty },set:{ if !$0 { error = "" } })) {
                Button("好") { error = "" }
            } message: { Text(error) }
    }
}
#endif
