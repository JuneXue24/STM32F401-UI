import XCTest
@testable import UIResourceCore

final class ProjectTests: XCTestCase {
    func testProjectRoundTrip() throws {
        var p = StudioProject()
        let r = Raster(3, 2, background:.green)
        let id = try p.add(name:"彩色", category:"图像", kind:.image, raster:r)
        try p.put(Asset(id:65, name:"A", category:"字形", kind:.glyph, raster:r, advance:5))
        p.selected = [id,65]
        p.format = "A8"
        p.baseHex = "300000"
        p.glyphSize = 32
        var q = try StudioProject(data:p.encoded())
        XCTAssertEqual(q.chosen.count, 2)
        XCTAssertEqual(q.format, "A8")
        XCTAssertEqual(q.glyphSize, 32)
        XCTAssertEqual(q.partition, 0x500000)
        XCTAssertEqual(q.chosen.first?.advance, 5)
        XCTAssertEqual(q.chosen.last?.raster.bytes, r.bytes)
        XCTAssertEqual(try Pack.build(p.chosen).0, try Pack.build(q.chosen).0)
        XCTAssertEqual(try q.add(name:"副本", category:"图像", kind:.image, raster:r), id+1)
    }

    func testArchiveRejectsDamage() throws {
        var p = StudioProject()
        try p.add(name:"test", category:"test", kind:.image, raster:Raster(1,1))
        var root = try XCTUnwrap(try PropertyListSerialization.propertyList(from:p.encoded(), options:[], format:nil) as? [String:Any])
        var rows = try XCTUnwrap(root["records"] as? [[String:Any]])
        func encode() throws -> Data {
            try PropertyListSerialization.data(fromPropertyList:root, format:.binary, options:0)
        }
        root["records"] = rows + rows
        XCTAssertThrowsError(try StudioProject(data:encode()))
        rows[0]["rgba"] = Data([1,2,3,4])
        root["records"] = rows
        XCTAssertThrowsError(try StudioProject(data:encode()))
        root["version"] = 99
        root["records"] = []
        XCTAssertThrowsError(try StudioProject(data:encode()))
    }

    func testBuiltinIDsAndSelection() throws {
        var p = StudioProject()
        XCTAssertEqual(p.chosen.count,577)
        XCTAssertEqual(p.assets.first { $0.name == "unlock_success" }?.id,0x30003)
        XCTAssertEqual(p.assets.first { $0.name == "lock" }?.id,0x10000)
        XCTAssertThrowsError(try p.put(Asset(id:0x30003,name:"x",category:"x",kind:.image,raster:Raster(1,1))))
        p.selected = [UInt32.max]
        XCTAssertThrowsError(try StudioProject(data:p.encoded()))
        p.baseHex = "200001"
        XCTAssertEqual(p.partition,0)
    }
}
