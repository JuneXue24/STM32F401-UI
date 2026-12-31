import Foundation

public extension RGBA {
    var rgb565: UInt16 {
        UInt16(r >> 3) << 11 | UInt16(g >> 2) << 5 | UInt16(b >> 3)
    }
    init(rgb565 word: UInt16) {
        let r = UInt8(word >> 11), g = UInt8((word >> 5) & 63), b = UInt8(word & 31)
        self.init((r << 3) | (r >> 2), (g << 2) | (g >> 4), (b << 3) | (b >> 2))
    }

    private var luminance: Double {
        func linear(_ c: UInt8) -> Double {
            let v = Double(c)/255
            return v <= 0.04045 ? v/12.92 : pow((v+0.055)/1.055,2.4)
        }
        return 0.2126*linear(r) + 0.7152*linear(g) + 0.0722*linear(b)
    }
    func contrast(with other: RGBA) -> Double {
        let a = luminance, b = other.luminance
        return (max(a,b)+0.05)/(min(a,b)+0.05)
    }
    var readableInk: RGBA { contrast(with:.black) >= contrast(with:.white) ? .black : .white }
}

public struct RGBTheme: Codable, Equatable, Sendable {
    public var background, foreground, accent: UInt16
    public init(background: UInt16, foreground: UInt16, accent: UInt16) {
        self.background = background
        self.foreground = foreground
        self.accent = accent
    }

    public init(_ theme: StudioTheme) {
        let base = StudioPage.colors
        self.init(background:base[theme.background].rgb565,foreground:base[theme.foreground].rgb565,
                  accent:base[theme.accent].rgb565)
    }
    public var textContrast: Double { RGBA(rgb565:background).contrast(with:RGBA(rgb565:foreground)) }
    public var accentContrast: Double { RGBA(rgb565:background).contrast(with:RGBA(rgb565:accent)) }

    // Keep the legacy palette untouched. Custom themes use the lagoon role indices.
    var colors: [RGBA] {
        var result = StudioPage.colors
        result[8] = RGBA(rgb565:background)
        result[1] = RGBA(rgb565:foreground)
        result[9] = RGBA(rgb565:accent)
        return result
    }
}

public extension ThemeOptions {
    private struct File: Codable {
        let version: Int
        let options: ThemeOptions
    }

    var palette: RGBTheme { custom ?? RGBTheme(theme) }

    func themeData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        return try encoder.encode(File(version:1,options:self))
    }

    init(themeData data: Data) throws {
        guard data.count <= 16384 else { throw ProjectError.invalid }
        let file = try JSONDecoder().decode(File.self,from:data)
        guard file.version == 1 else { throw ProjectError.version }
        self = file.options
    }
}

public extension RGBTheme {
    static let minimumTextContrast = 4.5
    static let minimumAccentContrast = 3.0

    var needsCorrection: Bool {
        textContrast < Self.minimumTextContrast || accentContrast < Self.minimumAccentContrast
    }

    func corrected() -> RGBTheme {
        let base = RGBA(rgb565:background)
        func adjust(_ word: UInt16, minimum: Double) -> UInt16 {
            let source = RGBA(rgb565:word)
            guard base.contrast(with:source) < minimum else { return word }
            // Each ramp is monotone in luminance even after quantization. Search
            // for the first passing step on each and prefer the smaller blend.
            var best = (step:256, word:word)
            for end in [RGBA.black, RGBA.white] where base.contrast(with:end) >= minimum {
                func sample(_ step: Int) -> UInt16 {
                    func mix(_ a: UInt8, _ b: UInt8) -> UInt8 {
                        UInt8((Int(a)*(255-step) + Int(b)*step + 127)/255)
                    }
                    return RGBA(mix(source.r,end.r),mix(source.g,end.g),mix(source.b,end.b)).rgb565
                }
                var low = 1, high = 255
                while low < high {
                    let mid = (low + high)/2
                    if base.contrast(with:RGBA(rgb565:sample(mid))) >= minimum { high = mid }
                    else { low = mid + 1 }
                }
                if low < best.step { best = (low,sample(low)) }
            }
            return best.word
        }
        return RGBTheme(background:background,
                        foreground:adjust(foreground,minimum:Self.minimumTextContrast),
                        accent:adjust(accent,minimum:Self.minimumAccentContrast))
    }
}
