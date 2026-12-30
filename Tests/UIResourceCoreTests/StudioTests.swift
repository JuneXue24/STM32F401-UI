import XCTest
@testable import UIResourceCore

final class StudioTests: XCTestCase {
    func testCopyDeleteAndPersist() throws {
        var p = StudioProject()
        p.title = "待机"
        p.newPage(copy:true)
        p.page.background = 3
        let removed = p.active
        p.deletePage()
        XCTAssertEqual(p.page.background,2)
        p.newPage()
        XCTAssertGreaterThan(p.active,removed)
        let q = try StudioProject(data:p.encoded())
        XCTAssertEqual(q.active,p.active)
        XCTAssertEqual(q.sheets.first?.title,"待机")
        let d = try Pack.build(q.pageAssets()).0
        XCTAssertEqual(d.count,230496)
        try Pack.verify(d)
        p.baseHex = "7FF000"
        XCTAssertThrowsError(try p.pageAssets())
    }

    func testFaceSlots() throws {
        var p = StudioProject()
        let cp: Unicode.Scalar = "锁"
        let r = Raster(1,1,background:RGBA(255,255,255,127))
        let a = try p.setGlyph(cp,font:"A",size:16,raster:r,advance:16)
        let b = try p.setGlyph(cp,font:"A",size:24,raster:r,advance:24)
        let c = try p.setGlyph(cp,font:"B",size:24,raster:r,advance:24)
        XCTAssertEqual(Set([a,b,c]).count,3)
        XCTAssertEqual(b,0x40200000 | cp.value)
        p.selected = [a,b,c]
        var q = try StudioProject(data:p.encoded())
        XCTAssertEqual(try q.setGlyph(cp,font:"A",size:16,raster:r,advance:16),a)
        let (data,m) = try Pack.build(q.chosen)
        XCTAssertEqual(m.entries.map(\.format),[2,2,2])
        XCTAssertEqual(data[Int(m.entries[0].offset)],127)
        XCTAssertEqual(q.assets.count,580)
        XCTAssertEqual(q.fontIndex(for:m).map(\.size),[16,24,24])
        XCTAssertEqual(q.fontIndex(for:m).map(\.slot),[0,1,2])
    }

    func testOptionalIcons() throws {
        var p = StudioProject()
        try p.installDeviceIcons()
        let ids = p.assets.map(\.id)
        try p.installDeviceIcons()
        XCTAssertEqual(ids,p.assets.map(\.id))
        XCTAssertEqual(ids.count,595)
        XCTAssertEqual(try StudioProject(data:p.encoded()).assets.count,595)
    }
}
