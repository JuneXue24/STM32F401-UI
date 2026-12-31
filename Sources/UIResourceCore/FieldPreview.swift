import Foundation

/// Temporary inputs for the default font in ui_runtime.c. Never serialized.
public struct PreviewValues {
    public var hour = 9
    public var minute = 41
    public var battery = 86
    public var pinLength = 4
    public var label = "XYD"
    public init() {}
}

public extension StudioPage {
    func preview(_ assets: [Asset], values: PreviewValues?, session: ControlSession? = nil, checkContrast: Bool = false) throws -> (image: Raster, warnings: [String]) {
        var image = try composite(assets,transparent:false,session:session)
        guard let v = values else { return (image, []) }
        guard (0...23).contains(v.hour), (0...59).contains(v.minute),
              (0...100).contains(v.battery), (0...12).contains(v.pinLength)
        else { throw ProjectError.invalid }
        let strings = [String(format: "%02d:%02d", v.hour, v.minute), "\(v.battery)%",
                       String(repeating: "*", count: v.pinLength), v.label]
        var warnings = [String]()
        for (index, field) in fields.enumerated() where field.enabled {
            let title = LiveField.titles[index]
            let scalars = strings[index].unicodeScalars
            guard scalars.prefix(17).count <= 16 else {
                warnings.append("\(title)最多支持 16 个码点")
                continue
            }
            // Validate the entire run before drawing any of it.
            var run = [(Int, Raster)]()
            var pen = 0
            for scalar in scalars {
                let cp = scalar.value
                let id = cp < 127 ? cp : 0x20000000 + cp
                guard let glyph = assets.first(where: { $0.id == id && $0.kind == .glyph }) else {
                    warnings.append("\(title)缺少默认字形 " + String(format: "U+%04X", cp))
                    break
                }
                let mask = glyph.raster
                guard pen + mask.width <= field.width, mask.height <= field.height else {
                    warnings.append("\(title)超出 \(field.width)×\(field.height) 字段框")
                    break
                }
                run.append((pen, mask))
                pen += glyph.advance == 0 ? mask.width : Int(glyph.advance)
            }
            if run.count == scalars.prefix(17).count {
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
