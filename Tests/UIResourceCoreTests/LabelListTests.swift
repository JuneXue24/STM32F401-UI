import XCTest
@testable import UIResourceCore

final class LabelListTests: XCTestCase {
    let assets = StudioProject().assets

    func testParsingSelectionAndBounds() throws {
        var v = PreviewValues()
        try v.loadLabels(Data("\u{feff}A\r\n\r\n  B \nC\r".utf8))
        XCTAssertEqual(v.labels,["A","  B ","C"])
        v.selectLabel(1)
        v.selectLabel(9)
        XCTAssertEqual(v.label,"  B ")
        for data in [Data(),Data([255]),Data(repeating:65,count:16385),Data(String(repeating:"A\n",count:65).utf8)] {
            XCTAssertThrowsError(try v.loadLabels(data))
            XCTAssertEqual(v.label,"  B ")
        }
        try v.loadLabels(Data(String(repeating:"A\n",count:64).utf8))
        XCTAssertEqual(v.labels.count,64)
        XCTAssertEqual(v.selectedLabel,0)
    }

    func testWidthAndHeightCanComeFromDifferentSamples() throws {
        var v = PreviewValues()
        try v.loadLabels(Data("AAAA\nB".utf8))
        let glyphs = [Asset(id:65,name:"A",category:"",kind:.glyph,raster:Raster(5,7),advance:6),
                      Asset(id:66,name:"B",category:"",kind:.glyph,raster:Raster(9,18))]
        let fit = v.fieldFit(3,assets:glyphs)
        XCTAssertEqual([fit.width,fit.height],[23,18])
        v.selectLabel(1)
        XCTAssertEqual(v.fieldFit(3,assets:glyphs).width,23)
    }

    func testInvalidEntriesBlockExpansion() throws {
        var v = PreviewValues()
        try v.loadLabels(Data("A\n🪐\nABCDEFGHIJKLMNOPQ\nA\u{0}B".utf8))
        var p = StudioProject()
        p.page.fields[3].enabled = true
        let report = p.auditFields(values:v)
        XCTAssertEqual(report.expansionCount,0)
        let problem = try XCTUnwrap(report.rows.first?.messages.first)
        for i in 2...4 { XCTAssertTrue(problem.contains("第 \(i) 条")) }
    }

    func testReportAndSelectedPreview() throws {
        var v = PreviewValues()
        try v.loadLabels(Data("A\nUNLOCKED\nPIN".utf8))
        var p = StudioProject()
        p.page.fields[3] = LiveField(enabled:true,x:0,y:0,width:34,height:14)
        XCTAssertTrue(try p.page.preview(assets,values:v).warnings.isEmpty)
        v.selectLabel(1)
        XCTAssertFalse(try p.page.preview(assets,values:v).warnings.isEmpty)
        let report = p.auditFields(values:v)
        XCTAssertEqual(report.labelSampleCount,3)
        XCTAssertEqual(report.expansionCount,1)
        XCTAssertTrue(report.rows[0].messages[0].hasSuffix("序号 2"))
        XCTAssertFalse(String(decoding:try report.reportData(),as:UTF8.self).contains("UNLOCKED"))
        XCTAssertEqual(report.expandedProject.auditFields(values:v).issueCount,0)
    }
}
