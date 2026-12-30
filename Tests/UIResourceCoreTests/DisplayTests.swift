import XCTest
@testable import UIResourceCore

final class DisplayTests: XCTestCase {
    func testScreenRoundTrip() throws {
        for d in UIResourceCore.Display.allCases {
            var p = StudioProject()
            let original = p.active
            p.resizePages(to:d)
            let point = (d.width-1,d.height-1)
            p.page.stroke(from:point,to:point,color:1,size:1)
            p.newPage()
            XCTAssertEqual(p.display,d)
            XCTAssertEqual(p.page.display,d)
            XCTAssertEqual(p.pageBytes,32+2*(32+d.frameBytes))
            p.selectPage(original)
            let restored = try StudioProject(data:p.encoded())
            XCTAssertEqual(restored.active,original)
            XCTAssertEqual(restored.page.ink.last,UInt8(1))
            XCTAssertEqual(restored.page.ink.count,d.width*d.height)
            XCTAssertTrue(restored.page.fields.allSatisfy { $0.fits(d) })
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at:dir) }
            _ = try restored.exportPages(to:dir)
            let bin = try Data(contentsOf:dir.appendingPathComponent("ui_assets.bin"))
            XCTAssertEqual(bin.count,restored.pageBytes)
        }
    }

    func testSensorIcons() throws {
        var project = StudioProject()
        let count = project.assets.count
        try project.installSensorIcons()
        try project.installSensorIcons()
        XCTAssertEqual(project.assets.count,count+12)
        XCTAssertEqual(try StudioProject(data:project.encoded()).assets.count,count+12)
    }
}
