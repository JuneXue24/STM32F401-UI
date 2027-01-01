#if os(macOS)
import AppKit
import UIResourceCore

enum GlyphRenderer {
    enum Failure: LocalizedError {
        case unavailable(String)
        case unsupported(String)
        var errorDescription: String? {
            switch self {
            case .unavailable(let name): return "本机找不到字体「\(name)」，请先安装该字体。"
            case .unsupported(let code): return "当前字体不含 \(code)，本次没有添加字形。"
            }
        }
    }

    static func fill(_ values: PreviewValues, in project: inout StudioProject) throws -> Int {
        guard let slot = project.labelFontSlot else { throw ProjectError.invalid }
        let face = project.faces[slot]
        let size = CGFloat(face.size)
        let system = NSFont.systemFont(ofSize:size)
        guard let font = system.fontName == face.name ? system : NSFont(name:face.name,size:size),
              font.fontName == face.name else { throw Failure.unavailable(face.name) }
        let coverage = font.coveredCharacterSet
        return try project.fillLabelGlyphs(values) { scalar in
            guard coverage.contains(scalar) else {
                throw Failure.unsupported(String(format:"U+%04X",scalar.value))
            }
            return try render(scalar,font:font)
        }
    }

    static func render(_ scalar: Unicode.Scalar, font: NSFont) throws -> (Raster,UInt16) {
        let text = NSAttributedString(string:String(scalar),attributes:[.font:font,.foregroundColor:NSColor.white])
        let advance = Int(ceil(text.size().width)) + 2
        let width = max(Int(font.pointSize),advance + 2), height = Int(font.pointSize)*2
        guard (1...1024).contains(width), (1...1024).contains(height) else { throw ProjectError.invalid }
        let image = NSImage(size:NSSize(width:width,height:height),flipped:false) { _ in
            text.draw(at:NSPoint(x:2,y:CGFloat(height)-ceil(text.size().height)-2))
            return true
        }
        guard let cg = image.cgImage(forProposedRect:nil,context:nil,hints:nil),
              let raster = Raster.from(cg,width:width,height:height,mask:true) else { throw ProjectError.invalid }
        return (raster,UInt16(advance))
    }
}
#endif
