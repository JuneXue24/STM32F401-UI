import XCTest
@testable import UIResourceCore

final class LabelFontTests: XCTestCase {
    private func example() throws -> StudioProject {
        var p = StudioProject()
        _ = try p.setGlyph("B",font:"First",size:12,raster:Raster(4,7,background:.white),advance:6)
        _ = try p.setGlyph("A",font:"Second",size:12,raster:Raster(5,8,background:.white),advance:7)
        p.page.fields[3] = LiveField(enabled:true,x:5,y:50,width:12,height:8)
        XCTAssertTrue(p.selectLabelFont(1))
        return p
    }

    func testOnlyLabelUsesCustomSlot() throws {
        var p = try example()
        for i in 0..<3 { p.page.fields[i].enabled = true }
        var v = p.previewValues()
        v.label = "AA"
        let image = try p.page.preview(p.assets,values:v)
        XCTAssertTrue(image.warnings.isEmpty)
        XCTAssertEqual(image.image.pixel(5,50),p.page.palette[1])
        XCTAssertEqual(v.fieldFit(3,assets:p.assets).width,12)
        XCTAssertEqual(v.fieldFit(3,assets:p.assets).height,8)
        XCTAssertTrue(v.glyphCoverage(assets:p.assets).missing.isEmpty)
        XCTAssertEqual(p.auditFields(values:v).issueCount,0)
        v.label = "B"
        XCTAssertEqual(v.glyphCoverage(assets:p.assets).missingCharacters,"B")
        XCTAssertEqual(p.auditFields(values:v).issueCount,1)
        XCTAssertTrue(try p.page.preview(p.assets,values:v).warnings.first?.contains("槽 1") == true)
    }

    func testArchiveGuardAndReturnToDefault() throws {
        var p = try example()
        let data = try p.encoded()
        XCTAssertEqual(try StudioProject(data:data).labelFontSlot,1)
        var plist = try XCTUnwrap(PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any])
        XCTAssertEqual(plist["version"] as? Int,15)
        for (version,slot) in [(14,1),(15,-1),(15,2)] {
            plist["version"] = version
            plist["labelFontSlot"] = slot
            let invalid = try PropertyListSerialization.data(fromPropertyList:plist,format:.binary,options:0)
            XCTAssertThrowsError(try StudioProject(data:invalid))
            if version == 15 { XCTAssertFalse(p.selectLabelFont(slot)) }
        }
        XCTAssertEqual(p.labelFontSlot,1)
        XCTAssertTrue(p.selectLabelFont(nil))
        let old = try XCTUnwrap(PropertyListSerialization.propertyList(from:p.encoded(),format:nil) as? [String:Any])
        XCTAssertNil(old["labelFontSlot"])
        XCTAssertEqual(old["version"] as? Int,5)
    }

    func testHeaderReportAndDefaultIsolation() throws {
        var p = try example()
        let c = try p.pageCode(header:false)
        XCTAssertTrue(String(decoding:try p.pageCode(header:true),as:UTF8.self).contains("#define UI_LABEL_FONT_SLOT 1u"))
        var v = PreviewValues()
        v.label = "AA"
        let report = p.auditFields(values:v)
        XCTAssertEqual(report.issueCount,0)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with:report.reportData()) as? [String:Any])
        XCTAssertEqual(json["labelFontSlot"] as? Int,1)
        p.selectLabelFont(nil)
        XCTAssertFalse(String(decoding:try p.pageCode(header:true),as:UTF8.self).contains("UI_LABEL_FONT_SLOT"))
        XCTAssertEqual(c,try p.pageCode(header:false))
        XCTAssertEqual(p.auditFields(values:v).issueCount,1)
    }

    func testFillPreservesExistingGlyphAndUsesActiveSlot() throws {
        var p = try example()
        var values = PreviewValues()
        try values.loadLabels(Data("ABA\n中B".utf8))
        let initial = p.assets
        var calls = [Unicode.Scalar]()
        let count = try p.fillLabelGlyphs(values) { scalar in
            calls.append(scalar)
            return (Raster(4,6,background:.white),5)
        }
        XCTAssertEqual(count,2)
        XCTAssertEqual(calls,["B","中"])
        let saved = try StudioProject(data:p.encoded())
        XCTAssertEqual(saved.assets.count,initial.count + 2)
        let original = try XCTUnwrap(saved.assets.first { $0.id == 0x40200041 })
        XCTAssertEqual(original.advance,7)
        XCTAssertEqual(original.raster.width,5)
        XCTAssertTrue(saved.previewValues(values).glyphCoverage(assets:saved.assets).missing.isEmpty)
        XCTAssertEqual(try p.fillLabelGlyphs(values) { _ in throw ProjectError.invalid },0)
    }

    func testFillRollsBackAfterPartialRender() throws {
        var p = try example()
        let ids = p.assets.map(\.id)
        var values = PreviewValues()
        values.label = "BCD"
        XCTAssertThrowsError(try p.fillLabelGlyphs(values) { scalar in
            if scalar == "C" { throw ProjectError.capacity }
            return (Raster(4,6,background:.white),5)
        })
        XCTAssertEqual(p.assets.map(\.id),ids)
        XCTAssertEqual(p.labelFontSlot,1)
    }

    func testFillRejectsInvalidSamplesAndDefaultBeforeRendering() throws {
        var p = try example()
        var values = PreviewValues()
        for label in ["", "B\u{0}", String(repeating:"中",count:17), "AB"] {
            if label == "AB" { p.selectLabelFont(nil) }
            values.label = label
            XCTAssertThrowsError(try p.fillLabelGlyphs(values) { _ in
                XCTFail("Unexpected render")
                throw ProjectError.invalid
            })
        }
    }
}
