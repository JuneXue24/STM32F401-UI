import Foundation

// Keep the default lookup identical to UI_GLYPH_ID in ui_pack.h.
func defaultGlyphID(_ scalar: UInt32) -> UInt32 {
    scalar < 127 ? scalar : 0x20000000 + scalar
}

public struct GlyphCoverage: Encodable, Sendable {
    public struct Missing: Encodable, Identifiable, Sendable {
        public let scalar: UInt32
        public let samples: [Int]
        public var id: UInt32 { scalar }
        public var code: String { String(format:"U+%04X",scalar) }
        public var character: String { Unicode.Scalar(scalar).map(String.init) ?? "" }
    }

    public let labelFontSlot: Int?
    public let sampleCount: Int
    public let missing: [Missing]
    public let uniqueCount: Int
    public let completeFontSlots: [UInt32]
    public let allCharacters: String
    public var missingCharacters: String { missing.map(\.character).joined() }

    // Only the explicit copy action returns the complete character inventory.
    private enum CodingKeys: String, CodingKey {
        case labelFontSlot, sampleCount, missing, uniqueCount, completeFontSlots
    }
}

public extension PreviewValues {
    /// Font slots do not fall back to the default font for individual characters.
    func glyphCoverage(assets: [Asset]) -> GlyphCoverage {
        var order = [UInt32]()
        var uses = [UInt32:[Int]]()
        for (index,label) in labels.enumerated() {
            for scalar in label.unicodeScalars {
                let cp = scalar.value
                if uses[cp] == nil { order.append(cp) }
                if uses[cp]?.last != index + 1 { uses[cp,default:[]].append(index+1) }
            }
        }
        var ids = Set<UInt32>()
        var slots = [UInt32:Int]()
        for glyph in assets where glyph.kind == .glyph && ids.insert(glyph.id).inserted {
            if glyph.id >> 30 == 1, uses[glyph.id & 0x1FFFFF] != nil {
                slots[(glyph.id >> 21) & 511,default:0] += 1
            }
        }
        let missing = order.compactMap { cp -> GlyphCoverage.Missing? in
            guard !ids.contains(glyphID(cp,field:3)), let samples = uses[cp] else { return nil }
            return GlyphCoverage.Missing(scalar:cp,samples:samples)
        }
        let full = slots.compactMap { $0.value == order.count ? $0.key : nil }.sorted()
        let characters = String(String.UnicodeScalarView(order.compactMap(Unicode.Scalar.init)))
        return GlyphCoverage(labelFontSlot:labelFontSlot,sampleCount:labels.count,missing:missing,uniqueCount:order.count,
                             completeFontSlots:full,allCharacters:characters)
    }
}
