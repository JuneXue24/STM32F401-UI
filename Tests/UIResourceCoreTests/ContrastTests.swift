import XCTest
@testable import UIResourceCore

final class ContrastTests: XCTestCase {
    func testCorrectionAcrossEveryBackground() {
        for word in UInt16.min...UInt16.max {
            let input = RGBTheme(background:word,foreground:word,accent:word)
            let fixed = input.corrected()
            guard fixed.background == word, fixed.textContrast >= 4.5, fixed.accentContrast >= 3 else {
                return XCTFail("无法调整背景色 \(word)")
            }
        }
    }

    func testOnlyFailingRolesChange() throws {
        for bg: UInt16 in [0,0xffff,0x1084,0xbeef] {
            let ink = RGBA(rgb565:bg).readableInk.rgb565
            let first = RGBTheme(background:bg,foreground:ink,accent:bg).corrected()
            XCTAssertEqual(first.foreground,ink)
            XCTAssertFalse(first.needsCorrection)
            let second = RGBTheme(background:bg,foreground:bg,accent:ink).corrected()
            XCTAssertEqual(second.accent,ink)
            XCTAssertFalse(second.needsCorrection)
            XCTAssertEqual(second.corrected(),second)
            var options = ThemeOptions(.lagoon)
            options.custom = second
            XCTAssertEqual(try ThemeOptions(themeData:options.themeData()),options)
        }
    }

    func testLocalInkUnderGlyphAndUnchangedPreview() throws {
        let assets = StudioProject().assets
        for display in Display.allCases {
            var page = StudioPage(display:display)
            page.background = 2
            page.fields[0].enabled = true
            let field = page.fields[0]
            let glyph = try XCTUnwrap(assets.first { $0.id == 48 && $0.kind == .glyph }).raster
            let i = try XCTUnwrap((0..<glyph.width*glyph.height).first {
                glyph.pixel($0 % glyph.width,$0 / glyph.width).a >= 128
            })
            let x = field.x + i % glyph.width, y = field.y + i / glyph.width
            page.stroke(from:(x,y),to:(x,y),color:1,size:1)
            let usual = try page.preview(assets,values:PreviewValues())
            let checked = try page.preview(assets,values:PreviewValues(),checkContrast:true)
            XCTAssertTrue(usual.warnings.isEmpty)
            XCTAssertTrue(checked.image.bytes == usual.image.bytes)
            XCTAssertEqual(checked.warnings.count,1)
            XCTAssertTrue(checked.warnings.first?.contains("时间") == true)
            page.showInk = false
            XCTAssertTrue(try page.preview(assets,values:PreviewValues(),checkContrast:true).warnings.isEmpty)
        }
    }
}
