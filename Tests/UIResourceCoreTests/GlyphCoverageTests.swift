import XCTest
@testable import UIResourceCore

final class GlyphCoverageTests: XCTestCase {
    private func glyph(_ id:UInt32) -> Asset {
        Asset(id:id,name:"test",category:"",kind:.glyph,raster:Raster(3,4))
    }

    func testStableOrderAndUniqueSampleNumbers() throws {
        var values = PreviewValues()
        try values.loadLabels(Data("甲A甲🪐\n乙甲\n🪐乙".utf8))
        let result = values.glyphCoverage(assets:[glyph(65)])
        XCTAssertEqual(result.allCharacters,"甲A🪐乙")
        XCTAssertEqual(result.missingCharacters,"甲🪐乙")
        XCTAssertEqual(result.missing.map(\.code),["U+7532","U+1FA90","U+4E59"])
        XCTAssertEqual(result.missing.map(\.samples),[[1,2],[1,3],[2,3]])
        XCTAssertEqual(result.uniqueCount,4)
        let data = try JSONEncoder().encode(result)
        XCTAssertFalse(String(decoding:data,as:UTF8.self).contains("甲"))
    }

    func testCustomSlotsCannotMixWithDefaultOrEachOther() throws {
        var values = PreviewValues()
        try values.loadLabels(Data("A\nB".utf8))
        let assets = [glyph(65),glyph(0x40000042),glyph(0x40200041),
                      glyph(0x40400041),glyph(0x40400042),glyph(0x40400042)]
        let result = values.glyphCoverage(assets:assets)
        XCTAssertEqual(result.missingCharacters,"B")
        XCTAssertEqual(result.completeFontSlots,[2])
        XCTAssertEqual(values.fieldFit(3,assets:assets).problem,"第 2 条缺少默认字形 U+0042")
    }

    func testDefaultIDsAndNonGlyphAssets() {
        var values = PreviewValues()
        values.label = "A甲"
        var other = glyph(65)
        other.kind = .icon
        let assets = [other,glyph(0x20007532)]
        XCTAssertEqual(values.glyphCoverage(assets:assets).missingCharacters,"A")
        XCTAssertTrue(values.glyphCoverage(assets:assets + [glyph(65)]).missing.isEmpty)
    }

    func testCoverageIndependentOfLengthAndPreviewSelection() throws {
        var values = PreviewValues()
        try values.loadLabels(Data("A\nABCDEFGHIJKLMNOPQ".utf8))
        values.selectLabel(1)
        let result = values.glyphCoverage(assets:StudioProject.defaults)
        XCTAssertTrue(result.missing.isEmpty)
        XCTAssertEqual(result.uniqueCount,17)
        XCTAssertNotNil(values.fieldFit(3,assets:StudioProject.defaults).problem)
    }
}
