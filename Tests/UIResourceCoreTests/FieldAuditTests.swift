import XCTest
@testable import UIResourceCore

final class FieldAuditTests: XCTestCase {
    func testMultiplePagesAndPersistence() throws {
        var p = StudioProject()
        p.page.fields[0] = LiveField(enabled:true,x:220,y:230,width:20,height:10,color:5)
        let first = p.active
        p.newPage()
        p.page.fields[1] = LiveField(enabled:true,x:0,y:0,width:34,height:22)
        let last = p.active
        p.selectPage(first)
        let report = p.auditFields(values:PreviewValues())
        XCTAssertEqual(report.rows.map(\.pageID),[first,last])
        XCTAssertEqual(report.issueCount,2)
        XCTAssertEqual(report.expansionCount,2)
        XCTAssertEqual(p.page.fields[0].width,20)
        let next = try StudioProject(data:report.expandedProject.encoded())
        XCTAssertEqual(next.active,first)
        let f = next.page.fields[0]
        XCTAssertEqual([f.x,f.y,f.width,f.height,f.color],[182,226,58,14,5])
        XCTAssertEqual(next.sheets[1].content.fields[1].height,22)
        XCTAssertEqual(next.sheets[1].content.fields[1].width,46)
        XCTAssertEqual(next.auditFields(values:PreviewValues()).issueCount,0)
        XCTAssertTrue(try p.page.render(p.assets).bytes == next.page.render(next.assets).bytes)
    }

    func testSimultaneousExpansionConflictAndIndependentField() {
        var p = StudioProject()
        p.page.fields[0] = LiveField(enabled:true,x:150,y:20,width:20,height:14)
        p.page.fields[1] = LiveField(enabled:true,x:230,y:20,width:10,height:14)
        p.page.fields[3] = LiveField(enabled:true,x:0,y:34,width:1,height:1)
        let report = p.auditFields(values:PreviewValues())
        XCTAssertEqual(report.issueCount,3)
        XCTAssertEqual(report.expansionCount,1)
        XCTAssertTrue(report.rows.prefix(2).allSatisfy { $0.messages.last?.contains("冲突") == true })
        XCTAssertEqual(report.expandedProject.page.fields[0].width,20)
        XCTAssertEqual(report.expandedProject.page.fields[1].width,10)
        XCTAssertTrue(report.expandedProject.page.fieldOverlapWarnings.isEmpty)
    }

    func testExistingOverlapAndDisabledFields() {
        var p = StudioProject()
        XCTAssertTrue(p.auditFields(values:PreviewValues()).rows.isEmpty)
        p.page.fields[0].enabled = true
        p.page.fields[1] = p.page.fields[0]
        let report = p.auditFields(values:PreviewValues())
        XCTAssertEqual(report.issueCount,2)
        XCTAssertEqual(report.expansionCount,0)
        XCTAssertTrue(report.rows.allSatisfy { $0.messages.first?.contains("重叠") == true })
        p.page.fields[1].enabled = false
        XCTAssertEqual(p.auditFields(values:PreviewValues()).issueCount,0)
    }

    func testUnsupportedLabelAndPanelCapacity() {
        var p = StudioProject()
        p.resizePages(to:.smallPortrait)
        p.page.fields[2].enabled = true
        p.page.fields[3].enabled = true
        var values = PreviewValues()
        values.label = "🪐"
        let report = p.auditFields(values:values)
        XCTAssertEqual(report.issueCount,2)
        XCTAssertEqual(report.expansionCount,0)
        XCTAssertTrue(report.rows[0].messages.contains { $0.contains("超出屏幕") })
        XCTAssertTrue(report.rows[1].messages.contains { $0.contains("缺少默认字形") })
    }
}
