import XCTest
@testable import UIResourceCore

final class FieldPreviewTests: XCTestCase {
    let assets = StudioProject().assets

    func testStaticAndDynamicOnEveryPanel() throws {
        for panel in UIResourceCore.Display.allCases {
            var page = StudioPage(display: panel)
            let original = try page.render(assets).bytes
            XCTAssertEqual(try page.preview(assets, values: PreviewValues()).image.bytes, original)
            for i in 0..<4 { page.fields[i].enabled = true }
            let result = try page.preview(assets, values: PreviewValues())
            XCTAssertEqual(result.warnings, [])
            XCTAssertNotEqual(result.image.bytes, original)
            XCTAssertEqual(try page.preview(assets, values: nil).image.bytes, original)
        }
    }

    func testAtomicRejectionAndAdvance() throws {
        var page = StudioPage()
        page.fields[3].enabled = true
        var values = PreviewValues()
        let original = try page.render(assets).bytes
        for invalid in ["A🪐", String(repeating: "A", count: 17)] {
            values.label = invalid
            let result = try page.preview(assets, values: values)
            XCTAssertEqual(result.warnings.count, 1)
            XCTAssertEqual(result.image.bytes, original)
        }
        values.label = "AB"
        page.fields[3].width = 21
        XCTAssertEqual(try page.preview(assets, values: values).image.bytes, original)
        page.fields[3].width = 22
        XCTAssertTrue(try page.preview(assets, values: values).warnings.isEmpty)
    }

    func testPinAndBatteryLimits() throws {
        var page = StudioPage()
        page.fields[2].enabled = true
        var values = PreviewValues()
        values.pinLength = 0
        let base = try page.render(assets)
        XCTAssertEqual(try page.preview(assets, values: values).image.bytes, base.bytes)
        values.pinLength = 12
        values.battery = 100
        page.fields[1].enabled = true
        XCTAssertTrue(try page.preview(assets, values: values).warnings.isEmpty)
        values.pinLength = 13
        XCTAssertThrowsError(try page.preview(assets, values: values))
    }
}
