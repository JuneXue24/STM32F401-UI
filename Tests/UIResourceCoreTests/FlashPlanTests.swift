import XCTest
@testable import UIResourceCore

final class FlashPlanTests: XCTestCase {
    func testFirstFitAccountsForErasePaddingAndOverlaps() throws {
        let a = try FlashReservation(start:"201FFF",end:"202001")
        let b = try FlashReservation(start:"202000",end:"203000")
        let c = try FlashReservation(start:"204000",end:"205000")
        let regions = [c,b,a]
        XCTAssertEqual(FlashPlan.capacity(at:0x200000,avoiding:regions),4096)
        XCTAssertEqual(FlashPlan.capacity(at:0x201000,avoiding:regions),0)
        XCTAssertEqual(FlashPlan.firstFit(from:0x200000,bytes:4096,avoiding:regions),0x200000)
        XCTAssertEqual(FlashPlan.firstFit(from:0x200000,bytes:4097,avoiding:regions),0x205000)
        XCTAssertEqual(FlashPlan.firstFit(from:0x201001,bytes:1,avoiding:regions),0x203000)
        XCTAssertEqual(FlashPlan.firstFit(from:0x7ff000,bytes:4096,avoiding:regions),0x7ff000)
        XCTAssertNil(FlashPlan.firstFit(from:0x7ff000,bytes:4097,avoiding:regions))
        XCTAssertNil(FlashPlan.firstFit(from:0,bytes:Int.max,avoiding:[]))
        XCTAssertNil(FlashPlan.firstFit(from:-1,bytes:1,avoiding:[]))
        XCTAssertEqual(FlashPlan.capacity(at:Int.max,avoiding:[]),0)
    }

    func testPlansMatchBruteForce() throws {
        let regions = try [("201001","210000"),("2FFFFF","310000"),("7FFE00","800000")].map {
            try FlashReservation(start:$0.0,end:$0.1)
        }
        for address in stride(from:0x200000,to:0x800000,by:4096) {
            for bytes in [1,4096,4097,76480] {
                let expected = stride(from:address,to:0x800000,by:4096).first { start in
                    let end = start+((bytes+4095)/4096)*4096
                    return end <= 0x800000 && !regions.contains { $0.start < end && start < $0.endExclusive }
                }
                XCTAssertEqual(FlashPlan.firstFit(from:address,bytes:bytes,avoiding:regions),expected)
            }
        }
    }

    func testBlockedExportAndAnalysis() throws {
        var p = StudioProject()
        let region = try FlashReservation(start:"200001",end:"201001")
        try p.setFlashReservations([region])
        XCTAssertEqual(p.partition,0)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        XCTAssertThrowsError(try p.exportRuntime(to:folder))
        XCTAssertFalse(FileManager.default.fileExists(atPath:folder.path))
        let report = try p.flashReport(.runtime)
        let data = try report.json(reservations:p.flashReservations)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any])
        XCTAssertEqual(json["availableBytes"] as? Int,0)
        XCTAssertEqual(json["suggestedUIF2Base"] as? Int,0x202000)
        XCTAssertEqual(p.partition,0)
        p.baseHex = "202000"
        let result = try p.exportRuntime(to:folder)
        XCTAssertEqual(result.baseAddress,0x202000)
        XCTAssertEqual(result.totalBytes,report.compressedBytes)
    }

    func testArchiveMigrationAndRejectedInput() throws {
        var p = StudioProject()
        let baseline = try p.encoded()
        let a = try FlashReservation(start:"200000",end:"201000")
        let b = try FlashReservation(start:"020000",end:"100000")
        try p.setFlashReservations([a,b])
        XCTAssertThrowsError(try p.setFlashReservations([a,a]))
        let tooMany = try (1...65).map { try FlashReservation(start:String($0,radix:16),end:"100") }
        XCTAssertThrowsError(try p.setFlashReservations(tooMany))
        let data = try p.encoded()
        var restored = try StudioProject(data:data)
        XCTAssertEqual(restored.flashReservations,[b,a])
        try restored.setFlashReservations([])
        func plist(_ data:Data) throws -> [String:Any] {
            try XCTUnwrap(PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any])
        }
        XCTAssertEqual(try plist(restored.encoded())["version"] as? Int,try plist(baseline)["version"] as? Int)
        var doc = try plist(data)
        XCTAssertEqual(doc["version"] as? Int,16)
        func invalid(_ dict:[String:Any]) throws {
            let encoded = try PropertyListSerialization.data(fromPropertyList:dict,format:.binary,options:0)
            XCTAssertThrowsError(try StudioProject(data:encoded))
        }
        doc["version"] = 15
        try invalid(doc)
        doc["version"] = 16
        doc["flashReservations"] = [["start":-1,"endExclusive":100]]
        try invalid(doc)
        doc["flashReservations"] = nil
        try invalid(doc)
    }
}

extension FlashPlanTests {
    func testGapsExcludePartialSectorsAndMergeNestedReservations() throws {
        let regions = try [("1000","2000"),("201FFF","203001"),("202000","202001"),
                           ("204001","205000"),("7FFFFF","800000")].map {
            try FlashReservation(start:$0.0,end:$0.1)
        }
        let gaps = FlashPlan.gaps(from:0x200000,avoiding:regions.reversed())
        XCTAssertEqual(gaps.map(\.start),[0x200000,0x205000])
        XCTAssertEqual(gaps.map(\.endExclusive),[0x201000,0x7FF000])
        XCTAssertEqual(gaps.map(\.bytes),[4096,0x5FA000])
        XCTAssertEqual(gaps.map(\.sectors),[1,0x5FA])
        XCTAssertEqual(FlashPlan.gaps(from:0x200001,avoiding:regions),Array(gaps.dropFirst()))
    }

    func testGapsRespectChipAndBaseLimits() throws {
        XCTAssertEqual(FlashPlan.gaps(from:0,avoiding:[]).first?.sectors,2048)
        for base in [Int.min,-1,0x7FF001,0x800000,Int.max] {
            XCTAssertTrue(FlashPlan.gaps(from:base,avoiding:[]).isEmpty)
        }
        let all = try FlashReservation(start:"0",end:"800000")
        XCTAssertTrue(FlashPlan.gaps(from:0,avoiding:[all]).isEmpty)
    }

    func testFragmentedSpaceCannotBeCombined() throws {
        let regions = try [("201000","202000"),("203000","800000")].map {
            try FlashReservation(start:$0.0,end:$0.1)
        }
        let report = try StudioProject().flashReport(.runtime)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with:report.json(reservations:regions)) as? [String:Any])
        let ranges = try XCTUnwrap(json["candidateRanges"] as? [[String:Int]])
        XCTAssertEqual(ranges.map { $0["start"] },[0x200000,0x202000])
        XCTAssertEqual(ranges.map { $0["bytes"] },[4096,4096])
        XCTAssertEqual(json["availableBytes"] as? Int,4096)
        XCTAssertNil(FlashPlan.firstFit(from:0x200000,bytes:4097,avoiding:regions))
    }
}
