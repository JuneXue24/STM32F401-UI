#if os(macOS)
import SwiftUI
import UIResourceCore

struct TextComposer: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typing: Bool
    @State private var draft: StudioProject
    @State private var layer: PageLayer
    @State private var style: LayerText
    @State private var fontName = ""
    @State private var failure = ""
    let commit: (StudioProject, UUID) -> Void

    init(project: StudioProject, layer: PageLayer, commit: @escaping (StudioProject, UUID) -> Void) {
        _draft = State(initialValue:project)
        _layer = State(initialValue:layer)
        _style = State(initialValue:layer.text ?? LayerText(""))
        self.commit = commit
    }

    var body: some View {
        let missing = style.valid ? style.missing(in:draft.assets) : ""
        let layout = try? style.layout(draft.assets,width:layer.width,height:layer.height)
        VStack(alignment:.leading,spacing:12) {
            Text("编辑文字").font(.title2.bold())
            TextEditor(text:$style.content).font(.body).focused($typing)
                .frame(height:78).border(.secondary.opacity(0.3))
            Picker("字库",selection:$style.slot) {
                Text("内置中文与像素 ASCII").tag(-1)
                ForEach(draft.faces.indices,id:\.self) { i in
                    Text("\(draft.faces[i].name) · \(draft.faces[i].size) px").tag(i)
                }
            }
            if let w = style.originalWidth, let h = style.originalHeight {
                HStack {
                    Text("按原文本框 \(w) × \(h) 排版后缩放")
                    Button("按当前尺寸重新排版") {
                        style.originalWidth = nil
                        style.originalHeight = nil
                    }
                }
            }
            HStack {
                Stepper("字号 \(style.size) px",value:$style.size,in:8...64)
                Stepper("字距 \(style.spacing)",value:$style.spacing,in:0...16)
                Stepper("行距 \(style.leading)",value:$style.leading,in:0...32)
            }
            HStack {
                Stepper("宽 \(layer.width)",value:$layer.width,in:1...draft.display.width)
                Stepper("高 \(layer.height)",value:$layer.height,in:1...draft.display.height)
                Toggle("加粗",isOn:$style.bold)
                Picker("对齐",selection:$style.edge) {
                    Text("左").tag(TextEdge.left)
                    Text("中").tag(TextEdge.center)
                    Text("右").tag(TextEdge.right)
                }.pickerStyle(.segmented).frame(width:150)
            }
            ZStack {
                Color.black
                if let layout { Thumb(raster:layout.image) }
            }.frame(height:112).clipShape(RoundedRectangle(cornerRadius:8))
            if let layout {
                Text("\(layout.lines) 行 · 需要高度 \(layout.lines * (style.size + style.leading) - style.leading) px" +
                     (layout.overflow ? " · 超出文本框，请调大宽高或缩小字号" : ""))
                    .foregroundStyle(layout.overflow ? Color.orange : Color.secondary)
            } else if !missing.isEmpty {
                Text("当前字库缺少 " + String(missing.prefix(40))).foregroundStyle(.orange)
            } else {
                Text("输入 1～1024 个 Unicode 标量，可回车换行。请用空格代替制表符。")
            }
            HStack {
                TextField("PostScript 字体名，留空使用系统字体",text:$fontName)
                Button("生成并选用字库") { generate() }.disabled(!style.valid)
            }
            Text("仅生成当前文字所需字形。请确认有权嵌入和导出该字体。取消会放弃本次生成。")
                .font(.caption).foregroundStyle(.secondary)
            if !failure.isEmpty { Text(failure).foregroundStyle(.red).lineLimit(2) }
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("应用") { apply() }.disabled(layout?.overflow != false)
                    .keyboardShortcut(.return,modifiers:.command)
            }
        }.padding(22).frame(width:550).onAppear {
            typing = true
            fontName = style.slot >= 0 ? draft.faces[style.slot].name : draft.fontName
        }
    }

    private func generate() {
        let size = CGFloat(style.size)
        guard let font = fontName.isEmpty ? NSFont.systemFont(ofSize:size) : NSFont(name:fontName,size:size)
        else { failure = "找不到该字体"; return }
        var batch = draft
        do {
            let slot = batch.faces.firstIndex { $0.name == font.fontName && $0.size == style.size } ?? batch.faces.count
            guard slot < 512 else { throw ProjectError.capacity }
            var target = style
            target.slot = slot
            let coverage = font.coveredCharacterSet
            for c in target.missing(in:batch.assets).unicodeScalars {
                guard coverage.contains(c) else { failure = "字体不含「\(c)」，请选择其他字体"; return }
                let t = NSAttributedString(string:String(c),attributes:[.font:font,.foregroundColor:NSColor.white])
                let w = Int(ceil(t.size().width))+4, h = Int(ceil(t.size().height))+4
                guard (1...1024).contains(w), (1...1024).contains(h) else { throw ProjectError.invalid }
                let image = NSImage(size:NSSize(width:w,height:h),flipped:false) { _ in
                    t.draw(at:NSPoint(x:2,y:2))
                    return true
                }
                guard let cg = image.cgImage(forProposedRect:nil,context:nil,hints:nil),
                      let raster = Raster.from(cg,width:w,height:h,mask:true) else { throw ProjectError.invalid }
                try batch.setGlyph(c,font:font.fontName,size:style.size,raster:raster,advance:UInt16(w))
            }
            draft = batch
            style = target
            failure = ""
        } catch { failure = error.localizedDescription }
    }

    private func apply() {
        var updated = draft
        var result = layer
        result.text = style
        result.move(toX:layer.x,y:layer.y,display:draft.display)
        if let i = updated.page.layers.firstIndex(where:{ $0.id == layer.id }) {
            updated.page.layers[i] = result
        } else { updated.page.layers.append(result) }
        do {
            try updated.page.validate(assets:updated.assets)
            commit(updated,result.id)
            dismiss()
        } catch { failure = error.localizedDescription }
    }
}
#endif
