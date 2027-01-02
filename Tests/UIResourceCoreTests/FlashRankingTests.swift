import XCTest
@testable import UIResourceCore

final class FlashRankingTests: XCTestCase {
    private func sample() throws -> FlashReport {
        var p = StudioProject()
        let raster = Raster(17,9,background:.white)
        let a = try p.add(name:"First",category:"Test",kind:.image,raster:raster)
        let b = try p.add(name:"Copy",category:"Test",kind:.image,raster:raster)
        let c = try p.add(name:"小图标",category:"图标",kind:.icon,raster:Raster(8,4,background:.white))
        p.selected = [a,b,c]
        p.format = "MONO1"
        return try p.flashReport(.library)
    }

    func testSharedPayloadAndBothAddresses() throws {
        let r = try sample()
        let a = r.resources[0], b = r.resources[1], c = r.resources[2]
        XCTAssertEqual(a.rawAddress,r.base+r.headerAndIndex)
        XCTAssertEqual(b.rawAddress,a.rawAddress+28)
        XCTAssertEqual(c.rawAddress,b.rawAddress+28)
        XCTAssertEqual(b.compressedAddress,a.compressedAddress)
        XCTAssertEqual(c.compressedAddress,a.compressedAddress+28)
        XCTAssertEqual(b.storedBytes,0)
        XCTAssertEqual(b.savedBytes,28)
        XCTAssertEqual(b.entry.sharedWith,a.id)
        XCTAssertEqual(r.resources.reduce(r.headerAndIndex){$0+$1.storedBytes},r.compressedBytes)
    }

    func testRankingAndSearch() throws {
        let r = try sample()
        XCTAssertEqual(r.ranked().map{$0.entry.name},["First","小图标","Copy"])
        XCTAssertEqual(r.ranked(order:.original).map{$0.entry.name},["First","Copy","小图标"])
        XCTAssertEqual(r.ranked(order:.savings).first?.entry.name,"Copy")
        XCTAssertEqual(r.ranked(group:"图片",query:" coPy ").count,1)
        XCTAssertEqual(r.ranked(group:"图标",query:"copy").count,0)
        XCTAssertEqual(r.ranked(query:"RAW").count,3)
        XCTAssertEqual(r.ranked(query:r.resources[0].idHex).count,1)
        XCTAssertEqual(r.ranked(query:"小图").count,1)
    }

    func testPhysicalOffsetsMatchBothBinaries() throws {
        var p = StudioProject()
        p.baseHex = "300000"
        let r = try p.flashReport(.library)
        let raw = try Pack.build(p.chosen).0
        let compressed = try Pack.compressed(p.chosen).0
        for (i,item) in r.resources.enumerated() {
            let offset = Pack.headerSize + i * Pack.entrySize + 16
            XCTAssertEqual(item.rawAddress-r.base,Int(raw.r32(offset)))
            XCTAssertEqual(item.compressedAddress-r.base,Int(compressed.r32(offset)))
            XCTAssertEqual(item.savedBytes,item.rawBytes-item.storedBytes)
        }
    }
}
