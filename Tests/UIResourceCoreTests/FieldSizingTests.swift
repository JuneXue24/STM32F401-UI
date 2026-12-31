import XCTest
@testable import UIResourceCore

final class FieldSizingTests: XCTestCase {
    private let assets = StudioProject().assets

    func testExpansionAtBottomRight() throws {
        var sample = PreviewValues()
        sample.label = "AB"
        for display in Display.allCases {
            var page = StudioPage(display:display)
            page.fields[3] = LiveField(enabled:true,x:display.width-1,y:display.height-1,width:1,height:1)
            let before = try page.render(assets)
            let failed = try page.preview(assets,values:sample)
            XCTAssertEqual(failed.warnings.count,1)
            XCTAssertTrue(before.bytes == failed.image.bytes)
            let box = try XCTUnwrap(page.expandedField(3,values:sample,assets:assets))
            XCTAssertEqual(box.width,22)
            XCTAssertEqual(box.x+box.width,display.width)
            XCTAssertEqual(box.y+box.height,display.height)
            XCTAssertTrue(box.fits(display))
            page.fields[3] = box
            let result = try page.preview(assets,values:sample)
            XCTAssertTrue(result.warnings.isEmpty)
            XCTAssertFalse(before.bytes == result.image.bytes)
            XCTAssertTrue(try page.render(assets).bytes == before.bytes)
            XCTAssertNil(page.expandedField(3,values:sample,assets:assets))
        }
    }

    func testLongSamplesAndInvalidInputs() throws {
        var sample = PreviewValues()
        sample.battery = 100
        sample.pinLength = 12
        for i in 0..<3 {
            var page = StudioPage()
            page.fields[i] = LiveField(enabled:true,x:0,y:0,width:1,height:30,color:5)
            let box = try XCTUnwrap(page.expandedField(i,values:sample,assets:assets))
            XCTAssertEqual(box.height,30)
            XCTAssertEqual(box.color,5)
            page.fields[i] = box
            XCTAssertTrue(try page.preview(assets,values:sample).warnings.isEmpty)
        }
        var page = StudioPage(display:.smallPortrait)
        page.fields[3] = LiveField(enabled:true,x:0,y:0,width:1,height:1)
        for text in ["🪐",String(repeating:"A",count:16),String(repeating:"A",count:17),""] {
            sample.label = text
            XCTAssertNil(page.expandedField(3,values:sample,assets:assets))
        }
        XCTAssertNil(page.expandedField(-1,values:sample,assets:assets))
        XCTAssertNil(page.expandedField(4,values:sample,assets:assets))
    }

    func testOverlapExcludesAdjacentAndDisabledBoxes() {
        var page = StudioPage(display:.landscape)
        page.fields[0] = LiveField(enabled:true,x:260,y:50,width:20,height:15)
        page.fields[1] = LiveField(enabled:true,x:280,y:50,width:20,height:15)
        XCTAssertTrue(page.fieldOverlapWarnings.isEmpty)
        page.fields[1].x -= 3
        XCTAssertEqual(page.fieldOverlapWarnings,["时间与电量字段框重叠 3×15 px"])
        page.fields[1].enabled = false
        XCTAssertTrue(page.fieldOverlapWarnings.isEmpty)
    }
}
