import XCTest
@testable import UIResourceCore

final class FlashAnalysisTests: XCTestCase {
    func testEraseIncludesTailButNotNextSector() throws {
        let x = FlashLayout(base:0x200000,bytes:257)
        XCTAssertEqual(x.pages,2)
        XCTAssertEqual(x.sectors,1)
        XCTAssertEqual(x.eraseEndExclusive,0x201000)
        XCTAssertNil(try x.conflict(start:0x020000,end:0x200000))
        XCTAssertEqual(try x.conflict(start:0x200100,end:0x200102),"写入范围重叠")
        XCTAssertEqual(try x.conflict(start:x.endExclusive,end:0x201000),"末扇区擦除范围重叠")
        XCTAssertNil(try x.conflict(start:x.eraseEndExclusive,end:0x800000))
        XCTAssertThrowsError(try x.conflict(start:1,end:1))
        XCTAssertThrowsError(try x.conflict(start:0,end:0x800001))
    }

    func testEverySectorAndPageBoundary() {
        for base in stride(from:0,to:0x800000,by:4096) {
            for n in [1,255,256,257,4095,4096,4097,0x800000-base,0x800001-base] {
                let layout = FlashLayout(base:base,bytes:n)
                let last = base+n-1
                XCTAssertEqual(layout.pages,last/256-base/256+1)
                XCTAssertEqual(layout.eraseEndExclusive,(last/4096+1)*4096)
                XCTAssertEqual(layout.overflowBytes,max(0,last+1-0x800000))
                XCTAssertEqual(layout.remainingBytes,max(0,2047-last/4096)*4096)
            }
        }
    }

    func testSelectionAndDeduplication() throws {
        var p = StudioProject()
        let r = Raster(17,9,background:.white)
        let first = try p.add(name:"First",category:"Test",kind:.image,raster:r)
        let next = try p.add(name:"Next",category:"Test",kind:.image,raster:r)
        p.selected = [first,next]
        p.format = "MONO1"
        let report = try p.flashReport(.library)
        XCTAssertEqual(report.originalBytes,32+64+2*28)
        XCTAssertEqual(report.entries.count,2)
        XCTAssertEqual(report.groups.first?.sharedCount,1)
        XCTAssertEqual(report.groups.first?.sharedBytes,28)
        XCTAssertEqual(report.entries.last?.sharedWith,first)
        XCTAssertEqual(report.compressedBytes,try Pack.compressed(p.chosen,format:.mono1).0.count)
        XCTAssertEqual(report.headerAndIndex + report.groups[0].storedBytes,report.compressedBytes)
    }

    func testOverflowAnalysisDoesNotOverrideExportGuard() throws {
        var p = StudioProject()
        for address in ["","100","800000","zz"] {
            p.baseHex = address
            XCTAssertThrowsError(try p.flashReport(.page))
        }
        p.baseHex = "7FF000"
        let report = try p.flashReport(.pages)
        XCTAssertGreaterThan(report.layout(compact:false).overflowBytes,0)
        XCTAssertThrowsError(try p.pageAssets(compact:false))
    }

    func testMovieDeltaAndEmptyMovie() throws {
        var p = StudioProject()
        XCTAssertThrowsError(try p.flashReport(.movie))
        let frame = try MovieFrame(Raster(240,240,background:.white),ms:100)
        p.movie = [frame,frame]
        let full = try p.flashReport(.movie,delta:false)
        let delta = try p.flashReport(.movie)
        XCTAssertLessThan(delta.originalBytes,full.originalBytes)
        XCTAssertEqual(full.originalBytes,32 + 64 + 2*115200)
    }

    func testRuntimeReportMatchesInstalledFiles() throws {
        var p = StudioProject()
        let id = try p.setGlyph("A",font:"Mini",size:12,raster:Raster(4,8,background:.white),advance:5)
        p.selected = [id]
        p.format = "MONO1"
        let report = try p.flashReport(.runtime)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        let actual = try p.exportRuntime(to:folder)
        XCTAssertEqual(actual.totalBytes,report.compressedBytes)
        XCTAssertEqual(actual.entries.map(\.crc32),report.entries.map(\.crc32))
        XCTAssertEqual(actual.entries.map(\.offset),report.entries.map(\.offset))
        XCTAssertEqual(report.fonts.count,2)
        XCTAssertEqual(report.fonts.reduce(0){ $0+$1.count },actual.entries.count-p.sheets.count)
        let bin = try Data(contentsOf:folder.appendingPathComponent("ui_assets.bin"))
        XCTAssertEqual(bin.count,report.compressedBytes)
        XCTAssertNoThrow(try Pack.verify(bin))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with:report.json()) as? [String:Any])
        XCTAssertEqual((json["uif2"] as? [String:Any])?["bytes"] as? Int,bin.count)
    }
}

extension FlashAnalysisTests {
    func testReservationInputAndOverlap() throws {
        let a = try FlashReservation(start:" 0X020000 ",end:"200000")
        let b = try FlashReservation(start:"200000",end:"0x800000")
        let c = try FlashReservation(start:"1FFFFF",end:"200001")
        XCTAssertFalse(a.overlaps(b))
        XCTAssertTrue(c.overlaps(a))
        XCTAssertTrue(b.overlaps(c))
        for bad in ["-1","+1","200000","","0x","zz","ff ff","000000000"] {
            XCTAssertThrowsError(try FlashReservation(start:bad,end:"200000"))
        }
        XCTAssertThrowsError(try FlashReservation(start:"0",end:"800001"))
        let report = try StudioProject().flashReport(.page)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with:report.json(reservations:[a,b])) as? [String:Any])
        let list = try XCTUnwrap(json["reservations"] as? [[String:Int]])
        XCTAssertEqual(list.first?["start"],0x20000)
        XCTAssertEqual(list.last?["endExclusive"],0x800000)
    }
}
