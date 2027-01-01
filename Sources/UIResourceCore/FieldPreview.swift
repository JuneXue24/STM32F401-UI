import Foundation

/// Temporary inputs for previewing fields in ui_runtime.c. Never serialized.
public struct PreviewValues: Sendable {
    public internal(set) var labelFontSlot: Int?

    func glyphID(_ cp: UInt32, field: Int) -> UInt32 {
        guard field == 3, let slot = labelFontSlot else { return defaultGlyphID(cp) }
        return 0x40000000 | (UInt32(slot) << 21) | cp
    }

    func missingGlyph(_ cp: UInt32, field: Int) -> String {
        let font = field == 3 ? labelFontSlot.map { "字体槽 \($0) " } : nil
        return (font.map { $0 + "缺少字形 " } ?? "缺少默认字形 ") + String(format:"U+%04X",cp)
    }

    public var hour = 9
    public var minute = 41
    public var battery = 86
    public var pinLength = 4
    public private(set) var labels = ["XYD"]
    public private(set) var selectedLabel = 0
    public var label: String {
        get { labels[selectedLabel] }
        set { labels[selectedLabel] = newValue }
    }

    public mutating func selectLabel(_ index: Int) {
        if labels.indices.contains(index) { selectedLabel = index }
    }

    public mutating func loadLabels(_ data: Data) throws {
        guard data.count <= 16384, var text = String(data:data,encoding:.utf8) else {
            throw LabelListError.invalidFile
        }
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        let lines = text.split(whereSeparator:{ $0.isNewline }).map(String.init)
        guard (1...64).contains(lines.count) else { throw LabelListError.count }
        labels = lines
        selectedLabel = 0
    }
    public init() {}
}

public extension StudioPage {
    func preview(_ assets: [Asset], values: PreviewValues?, session: ControlSession? = nil, checkContrast: Bool = false) throws -> (image: Raster, warnings: [String]) {
        var image = try composite(assets,transparent:false,session:session)
        guard let v = values else { return (image, []) }
        guard (0...23).contains(v.hour), (0...59).contains(v.minute),
              (0...100).contains(v.battery), (0...12).contains(v.pinLength)
        else { throw ProjectError.invalid }
        var warnings = [String]()
        for (index, field) in fields.enumerated() where field.enabled {
            let title = LiveField.titles[index]
            let layout = v.layout(index,assets)
            if let problem = layout.problem {
                warnings.append(title + problem)
            } else if layout.width > field.width || layout.height > field.height {
                warnings.append("\(title)需要 \(layout.width)×\(layout.height) px，超出 \(field.width)×\(field.height) 字段框")
            } else {
                let run = layout.run
                if checkContrast {
                    let ink = RGBA(rgb565:palette[field.color].rgb565)
                    var minimum = 21.0
                    var seen = Set<UInt16>()
                    for (offset, mask) in run {
                        for y in 0..<mask.height {
                            for x in 0..<mask.width where mask.pixel(x,y).a >= 128 {
                                let px = field.x + offset + x, py = field.y + y
                                guard (0..<image.width).contains(px), (0..<image.height).contains(py) else { continue }
                                let word = image.pixel(px,py).rgb565
                                if seen.insert(word).inserted {
                                    minimum = min(minimum,ink.contrast(with:RGBA(rgb565:word)))
                                }
                            }
                        }
                    }
                    if minimum < RGBTheme.minimumTextContrast {
                        warnings.append(title + String(format:"局部对比度最低 %.2f∶1，请调整底图或字段位置",minimum))
                    }
                }
                for (offset, mask) in run {
                    image.blit(mask, field.x + offset, field.y, palette[field.color])
                }
            }
        }
        return (image, warnings)
    }
}

private struct FieldLayout {
    var run = [(Int, Raster)]()
    var width = 0
    var height = 0
    var problem: String?
}

private extension PreviewValues {
    // Mirror the glyph run in ui_runtime.c. The last advance is not ink.
    func layout(_ index: Int, _ assets: [Asset]) -> FieldLayout {
        let strings = [String(format:"%02d:%02d",hour,minute), "\(battery)%",
                       String(repeating:"*",count:pinLength),label]
        let scalars = strings[index].unicodeScalars
        guard scalars.prefix(17).count <= 16 else { return FieldLayout(problem:"最多支持 16 个码点") }
        var result = FieldLayout()
        var pen = 0
        for scalar in scalars {
            let cp = scalar.value
            let id = glyphID(cp,field:index)
            guard let glyph = assets.first(where:{ $0.id == id && $0.kind == .glyph }) else {
                return FieldLayout(problem:missingGlyph(cp,field:index))
            }
            let mask = glyph.raster
            result.run.append((pen,mask))
            result.width = max(result.width,pen + mask.width)
            result.height = max(result.height,mask.height)
            pen += glyph.advance == 0 ? mask.width : Int(glyph.advance)
        }
        return result
    }
}

public extension StudioPage {
    func expandedField(_ index: Int, values: PreviewValues, assets: [Asset]) -> LiveField? {
        guard fields.indices.contains(index), LiveField.titles.indices.contains(index),
              fields[index].enabled, (0...12).contains(values.pinLength),
              (0...23).contains(values.hour), (0...59).contains(values.minute),
              (0...100).contains(values.battery) else { return nil }
        let layout = values.layout(index,assets)
        var result = fields[index]
        guard layout.problem == nil, layout.width <= display.width, layout.height <= display.height,
              layout.width > result.width || layout.height > result.height else { return nil }
        result.width = max(result.width,layout.width)
        result.height = max(result.height,layout.height)
        result.x = min(result.x,display.width-result.width)
        result.y = min(result.y,display.height-result.height)
        return result
    }

    var fieldOverlapWarnings: [String] {
        let boxes = fields
        var warnings = [String]()
        for i in LiveField.titles.indices where boxes.indices.contains(i) && boxes[i].enabled {
            let a = boxes[i]
            for j in 0..<i where boxes[j].enabled {
                let b = boxes[j]
                if let (w,h) = a.overlap(with:b) {
                    warnings.append("\(LiveField.titles[j])与\(LiveField.titles[i])字段框重叠 \(w)×\(h) px")
                }
            }
        }
        return warnings
    }
}

public enum LabelListError: LocalizedError {
    case invalidFile, count
    public var errorDescription: String? {
        switch self {
        case .invalidFile: return "请使用不超过 16 KiB 的 UTF-8 文本"
        case .count: return "请输入 1 至 64 条样例，空行会跳过"
        }
    }
}
