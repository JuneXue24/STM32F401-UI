import XCTest
@testable import UIResourceCore

final class LinkTests:XCTestCase {
    func testManifestBinding() throws {
        let a = Asset(id:42,name:"a",category:"sample",kind:.image,raster:Raster(32,32,background:.white))
        var b = a
        b.raster = Raster(32,32,background:.black)
        let (data,original) = try Pack.compressed([a])
        let (_,other) = try Pack.compressed([b])
        XCTAssertEqual(original.totalBytes,other.totalBytes)
        XCTAssertNoThrow(try StudioProject.validateCompanion(original,data:data))
        XCTAssertThrowsError(try StudioProject.validateCompanion(other,data:data))
        XCTAssertThrowsError(try StudioProject.validateCompanion(original,data:Data()))
    }
    func testReceiverExport() throws {
        let target=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:target)}
        try StudioProject.exportReceiver(to:target)
        for name in ["link_receiver.c","link_receiver.h","link_wire.h","link_port.example.c","DeviceLink.md"] {
            XCTAssertTrue(FileManager.default.fileExists(atPath:target.appendingPathComponent(name).path))
        }
    }
}
