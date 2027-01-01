import Foundation

public enum FieldAnchor: String, CaseIterable, Sendable {
    case leading = "左侧", center = "中心", trailing = "右侧"
}

public struct FieldFit: Sendable {
    public let width, height: Int
    public let problem: String?

    public func fitted(_ field: LiveField, on display: Display, anchor: FieldAnchor) -> LiveField? {
        guard field.enabled, problem == nil, width > 0, height > 0,
              width <= display.width, height <= display.height else { return nil }
        var box = field
        let difference = field.width - width
        switch anchor {
        case .leading: break
        case .center: box.x += difference / 2
        case .trailing: box.x += difference
        }
        box.width = width
        box.height = height
        box.x = min(max(0,box.x),display.width-width)
        box.y = min(max(0,box.y),display.height-height)
        return box
    }
}

public extension PreviewValues {
    /// Independent segments avoid laying out 1,440 strings on each canvas redraw.
    /// Track the furthest ink separately from the next pen position, as in ui_runtime.c.
    func fieldFit(_ index: Int, assets: [Asset]) -> FieldFit {
        func invalid(_ text: String) -> FieldFit { FieldFit(width:0,height:0,problem:text) }
        let groups: [[String]]
        switch index {
        case 0: groups = [Self.hours,[":"],Self.minutes]
        case 1: groups = [Self.percentages]
        case 2: groups = [[String(repeating:"*",count:12)]]
        case 3:
            guard !label.isEmpty else { return invalid("请输入文本样例") }
            guard label.unicodeScalars.prefix(17).count <= 16 else { return invalid("最多支持 16 个码点") }
            groups = [[label]]
        default: return invalid("未知字段")
        }
        var metrics = [UInt32:(width:Int,height:Int,advance:Int)]()
        var start = 0, width = 0, height = 0
        for group in groups {
            var next = start
            for text in group {
                var pen = start
                for scalar in text.unicodeScalars {
                    let cp = scalar.value
                    if metrics[cp] == nil {
                        let id = cp < 127 ? cp : 0x20000000 + cp
                        guard let glyph = assets.first(where:{ $0.id == id && $0.kind == .glyph }) else {
                            return invalid("缺少默认字形 " + String(format:"U+%04X",cp))
                        }
                        let mask = glyph.raster
                        metrics[cp] = (mask.width,mask.height,glyph.advance == 0 ? mask.width : Int(glyph.advance))
                    }
                    guard let metric = metrics[cp] else { return invalid("缺少字形尺寸") }
                    width = max(width,pen+metric.width)
                    height = max(height,metric.height)
                    pen += metric.advance
                }
                next = max(next,pen)
            }
            start = next
        }
        return FieldFit(width:width,height:height,problem:nil)
    }

    private static let hours = (0..<24).map { String(format:"%02d",$0) }
    private static let minutes = (0..<60).map { String(format:"%02d",$0) }
    private static let percentages = (0...100).map { "\($0)%" }
}
