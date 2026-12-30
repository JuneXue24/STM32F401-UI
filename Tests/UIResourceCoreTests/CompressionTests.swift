import XCTest
@testable import UIResourceCore

final class CompressionTests: XCTestCase {
    func testCompressedBudget() throws {
        let items = Catalog.all()
        let (data,m) = try Pack.compressed(items,capacity:232016)
        try Pack.verify(data)
        XCTAssertEqual(m.originalBytes,4326052)
        XCTAssertEqual(m.totalBytes,232016)
        XCTAssertEqual(m.entries.filter { $0.codec == 1 }.count,56)
        XCTAssertEqual(m.entries.filter { $0.sharedWith != nil }.count,1)
        XCTAssertThrowsError(try Pack.compressed(items,capacity:232015))
        var broken = data
        broken[100] ^= 1
        XCTAssertThrowsError(try Pack.verify(broken))
    }

    func testA8Precision() throws {
        for (alpha,codec) in [(UInt8(85),UInt8(4)),(17,5),(87,0)] {
            let r = Raster(17,9,background:RGBA(255,255,255,alpha))
            let a = Asset(id:0x40000041,name:"A",category:"glyph",kind:.glyph,raster:r)
            let (data,m) = try Pack.compressed([a])
            try Pack.verify(data)
            XCTAssertEqual(m.entries.first?.codec,codec)
        }
    }
}
