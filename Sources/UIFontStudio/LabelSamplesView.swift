#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import UIResourceCore

struct LabelSamplesView: View {
    @Binding var values: PreviewValues
    @Binding var project: StudioProject
    @State private var staged: StudioProject?
    private var assets: [Asset] { (staged ?? project).assets }
    let field: LiveField
    @State private var text: String
    @State private var error = ""
    @State private var checkingGlyphs = false
    @State private var copied = ""
    @Environment(\.dismiss) private var dismiss

    init(values: Binding<PreviewValues>, project: Binding<StudioProject>, field: LiveField) {
        _values = values
        _project = project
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

    private func copy(_ text: String, title: String) {
        let board = NSPasteboard.general
        board.clearContents()
        if board.setString(text,forType:.string) {
            copied = "已复制" + title
        } else {
            error = "无法写入剪贴板"
        }
    }

    private func coveragePanel(_ draft: PreviewValues) -> some View {
        let coverage = draft.glyphCoverage(assets:assets)
        let font = draft.labelFontSlot.map { "字体槽 \($0)" } ?? "默认字库"
        return VStack(alignment:.leading,spacing:8) {
            Text("共 \(coverage.uniqueCount) 个码点 · \(font)缺 \(coverage.missing.count) 个")
                .font(.headline)
            ScrollView {
                LazyVStack(alignment:.leading,spacing:6) {
                    if coverage.missing.isEmpty {
                        Label("\(font)已覆盖全部用字",systemImage:"checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                    ForEach(coverage.missing) { item in
                        HStack(alignment:.firstTextBaseline) {
                            Text(item.character).font(.title3).frame(width:26)
                            Text(item.code).font(.caption.monospaced())
                            Spacer()
                            Text("第 " + item.samples.map(String.init).joined(separator:"、") + " 条")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Divider()
                    }
                }
            }
            if !coverage.completeFontSlots.isEmpty {
                Text("覆盖全部用字的自定义槽：" + coverage.completeFontSlots.map(String.init).joined(separator:"、"))
                    .lineLimit(2).font(.caption)
            }
            if let slot = draft.labelFontSlot, !coverage.missing.isEmpty {
                Button("补齐 \(coverage.missing.count) 个缺字") {
                    do {
                        var batch = project
                        _ = try GlyphRenderer.fill(draft,in:&batch)
                        staged = batch
                        copied = ""
                    } catch { self.error = error.localizedDescription }
                }.buttonStyle(.borderedProminent)
                Text("槽 \(slot) · \(project.faces[slot].name) · 仅新增，保留已有字形")
                    .font(.caption).foregroundStyle(.secondary)
            } else if draft.labelFontSlot == nil && !coverage.missing.isEmpty {
                Text("要自动补字，请先在「全工程文本字体」中选择自定义槽。")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            HStack {
                Button("复制缺字") { copy(coverage.missingCharacters,title:"缺字") }
                    .disabled(coverage.missing.isEmpty)
                Button("复制全部用字") { copy(coverage.allCharacters,title:"全部用字") }
            }
            if !copied.isEmpty { Text(copied).font(.caption).foregroundStyle(.green) }
        }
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
                    Picker("检查内容",selection:$checkingGlyphs) {
                        Text("字段尺寸").tag(false)
                        Text("缺字清单").tag(true)
                    }.pickerStyle(.segmented).labelsHidden()
                    switch input {
                    case .failure(let problem):
                        Text(problem.localizedDescription).foregroundStyle(.orange)
                    case .success(let draft) where checkingGlyphs:
                        coveragePanel(draft)
                    case .success(let draft):
                        Text("当前字段框 · \(field.width)×\(field.height) px").font(.headline)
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
                Text(staged == nil ? "所有页面共用此列表。样例不会随工程保存。" : "待添加 \(assets.count - project.assets.count) 个字形。修改样例将重置补字预览。").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(staged == nil ? "应用样例" : "应用样例和字形") {
                    guard let list else { return }
                    if let staged { project = staged }
                    values = list
                    dismiss()
                }
                    .buttonStyle(.borderedProminent).disabled(list == nil)
            }
        }.padding(22).frame(width:680,height:470).tint(.pink)
            .onChange(of:text) { copied = ""; staged = nil }
            .alert("动态文本样例",isPresented:Binding(get:{ !error.isEmpty },set:{ if !$0 { error = "" } })) {
                Button("好") { error = "" }
            } message: { Text(error) }
    }
}
#endif
