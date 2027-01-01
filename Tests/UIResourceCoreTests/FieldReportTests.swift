import XCTest
@testable import UIResourceCore

final class FieldReportTests: XCTestCase {
    private func dictionary(_ data: Data) throws -> [String:Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any])
    }

    func testEmptyReport() throws {
        let audit = StudioProject().auditFields(values:PreviewValues())
        let report = try dictionary(audit.reportData())
        XCTAssertEqual(report["version"] as? Int,1)
        XCTAssertEqual(report["fieldCount"] as? Int,0)
        XCTAssertEqual(report["issueCount"] as? Int,0)
        XCTAssertEqual(report["pageCount"] as? Int,1)
    }

    func testReportKeepsOriginalGeometryAndSeparatesSuggestion() throws {
        var p = StudioProject()
        p.page.fields[0] = LiveField(enabled:true,x:230,y:20,width:10,height:14)
        let audit = p.auditFields(values:PreviewValues())
        let data = try audit.reportData()
        let report = try dictionary(data)
        XCTAssertEqual(report["issueCount"] as? Int,1)
        let row = try XCTUnwrap((report["fields"] as? [[String:Any]])?.first)
        XCTAssertEqual(row["requiredWidth"] as? Int,58)
        XCTAssertEqual(row["rgb565"] as? Int,65535)
        XCTAssertEqual((row["field"] as? [String:Any])?["width"] as? Int,10)
        XCTAssertEqual((row["expansion"] as? [String:Any])?["width"] as? Int,58)
        XCTAssertEqual(data,try audit.reportData())
    }

    func testRuntimeUsesChosenSampleWithoutSavingTextOrChangingFields() throws {
        var p = StudioProject()
        p.page.fields[3] = LiveField(enabled:true,x:0,y:0,width:40,height:24)
        var v = PreviewValues()
        v.label = "SampleNotSaved"
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        _ = try p.exportRuntime(to:folder,values:v)
        let data = try Data(contentsOf:folder.appendingPathComponent("ui_field_audit.json"))
        XCTAssertEqual(data,try p.auditFields(values:v).reportData())
        XCTAssertEqual(try dictionary(data)["issueCount"] as? Int,1)
        XCTAssertFalse(String(decoding:data,as:UTF8.self).contains(v.label))
        XCTAssertEqual(try Data(contentsOf:folder.appendingPathComponent("ui_pages.c")),try p.pageCode(header:false))
        XCTAssertEqual(p.page.fields[3].width,40)
    }

    func testInvalidColorCannotCrashCheck() throws {
        var p = StudioProject()
        p.page.fields[1].enabled = true
        p.page.fields[1].color = -1
        let audit = p.auditFields(values:PreviewValues())
        XCTAssertNil(audit.rows.first?.rgb565)
        XCTAssertEqual(audit.issueCount,1)
        XCTAssertNoThrow(try audit.reportData())
    }
}
