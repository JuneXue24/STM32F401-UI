import XCTest
@testable import UIResourceCore

final class HomeDelayTests: XCTestCase {
    func testDelayRangeAndArchiveVersion() throws {
        var p = StudioProject()
        XCTAssertEqual(p.homeDelay,0)
        for delay in StudioProject.homeDelays {
            XCTAssertTrue(p.setHomeDelay(delay))
            XCTAssertEqual(try StudioProject(data:p.encoded()).homeDelay,delay)
        }
        for bad in [-1,1,301,Int.max] {
            XCTAssertFalse(p.setHomeDelay(bad))
            XCTAssertEqual(p.homeDelay,300)
        }
        var plist = try XCTUnwrap(PropertyListSerialization.propertyList(from:p.encoded(),format:nil) as? [String:Any])
        XCTAssertEqual(plist["version"] as? Int,12)
        plist["version"] = 11
        let bytes = try PropertyListSerialization.data(fromPropertyList:plist,format:.binary,options:0)
        XCTAssertThrowsError(try StudioProject(data:bytes))
        XCTAssertTrue(p.setHomeDelay(0))
        let legacy = try XCTUnwrap(PropertyListSerialization.propertyList(from:p.encoded(),format:nil) as? [String:Any])
        XCTAssertNil(legacy["homeDelay"])
        XCTAssertNotEqual(legacy["version"] as? Int,12)
    }

    func testTimerDoesNotChangeFlashImage() throws {
        var p = StudioProject()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        var images = [Data]()
        for delay in [0,15] {
            p.setHomeDelay(delay)
            let folder = root.appendingPathComponent(String(delay))
            _ = try p.exportRuntime(to:folder)
            let map = try String(contentsOf:folder.appendingPathComponent("SmartLock/ui_smartlock_map.inc"),encoding:.utf8)
            XCTAssertTrue(map.contains("SL_HOME_SAMPLES \(delay*100)u"))
            images.append(try Data(contentsOf:folder.appendingPathComponent("ui_assets.bin")))
        }
        XCTAssertEqual(images.first,images.last)
    }
}
