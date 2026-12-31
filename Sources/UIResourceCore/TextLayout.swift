import Foundation

public enum TextEdge: String, Codable, Sendable, CaseIterable {
    case left, center, right
}

public struct LayerText: Codable, Sendable {
    public var content: String
    public var slot = -1
    public var size = 24
    public var spacing = 0
    public var leading = 2
    public var bold = false
    // Preserve line breaks when fitting an entire page to another panel.
    public var originalWidth: Int?
    public var originalHeight: Int?
    public var edge = TextEdge.left

    public init(_ content: String) { self.content = content }

    public var valid: Bool {
        (originalWidth == nil) == (originalHeight == nil) &&
        (1...320).contains(originalWidth ?? 1) && (1...320).contains(originalHeight ?? 1) &&
        (-1..<512).contains(slot) && (8...64).contains(size) &&
        (0...16).contains(spacing) && (0...32).contains(leading) &&
        content.utf8.count <= 4096 && content.unicodeScalars.count <= 1024 &&
        !content.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty &&
        content.unicodeScalars.allSatisfy { $0 == "\n" || ($0.value >= 32 && $0.value != 127) }
    }

    private func id(_ c: Unicode.Scalar) -> UInt32 {
        if (0..<512).contains(slot) { return 0x40000000 | UInt32(slot) << 21 | c.value }
        return c.value < 127 ? c.value : 0x20000000 + c.value
    }

    var ids: Set<UInt32> { Set(content.unicodeScalars.filter { $0 != "\n" }.map(id)) }

    public func missing(in assets: [Asset]) -> String {
        var seen = Set(assets.map(\.id))
        return String(String.UnicodeScalarView(content.unicodeScalars.filter { $0 != "\n" && seen.insert(id($0)).inserted }))
    }

    public func layout(_ assets: [Asset], width: Int, height: Int) throws -> (image: Raster, lines: Int, overflow: Bool) {
        guard valid, (1...320).contains(width), (1...320).contains(height) else { throw ProjectError.invalid }
        if let w = originalWidth, let h = originalHeight {
            var native = self
            native.originalWidth = nil
            native.originalHeight = nil
            let source = try native.layout(assets,width:w,height:h)
            return (source.image.resized(width,height),source.lines,source.overflow)
        }
        let needed = ids
        var glyphs = [UInt32: Asset]()
        for a in assets where a.kind == .glyph && needed.contains(a.id) { glyphs[a.id] = a }
        var result = Raster(width,height)
        var line = [(Asset,Int,Int)]()
        var used = 0, row = 0, overflow = false
        let weight = bold ? 1 : 0
        func flush() {
            let y = row * (size + leading)
            let offset = edge == .left ? 0 : max(0,width-used) / (edge == .center ? 2 : 1)
            if y+size > height || used > width { overflow = true }
            if y < height {
                for (asset,x,w) in line {
                    let glyph = asset.raster.resized(w,size)
                    result.blit(glyph,offset+x,y)
                    if bold { result.blit(glyph,offset+x+1,y) }
                }
            }
            row += 1
            line.removeAll(keepingCapacity:true)
            used = 0
        }
        for c in content.unicodeScalars {
            if c == "\n" { flush(); continue }
            guard let a = glyphs[id(c)] else { throw ProjectError.invalid }
            let h = a.raster.height
            let w = max(1,min(320,(a.raster.width*size+h/2)/h))
            let advance = max(w,(Int(a.advance)*size+h/2)/h) + weight
            if used > 0 && used+spacing+advance > width { flush() }
            if used > 0 { used += spacing }
            line.append((a,used,w))
            used += advance
        }
        flush()
        return (result,row,overflow)
    }
}

extension StudioProject {
    public var textGlyphIDs: Set<UInt32> {
        var result = Set<UInt32>()
        for sheet in sheets {
            for layer in sheet.content.layers {
                if let text = layer.text { result.formUnion(text.ids) }
            }
        }
        return result
    }
}
