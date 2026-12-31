import XCTest
@testable import UIResourceCore

final class BoardEventTests: XCTestCase {
    private func archive(_ p: StudioProject) throws -> [String:Any] {
        try XCTUnwrap(PropertyListSerialization.propertyList(from:p.encoded(),format:nil) as? [String:Any])
    }

    func testAllEventsRoundTripAndDeleteTarget() throws {
        var p = StudioProject()
        let original = try archive(p)["version"] as? Int
        p.newPage()
        let target = p.active
        for event in BoardEvent.allCases { XCTAssertTrue(p.bindEvent(event,to:target)) }
        XCTAssertEqual(try archive(p)["version"] as? Int,11)
        var restored = try StudioProject(data:p.encoded())
        for event in BoardEvent.allCases { XCTAssertEqual(restored.eventTarget(event),target) }
        restored.deletePage()
        for event in BoardEvent.allCases { XCTAssertNil(restored.eventTarget(event)) }
        XCTAssertEqual(try archive(restored)["version"] as? Int,original)
    }

    func testRejectForeignOrDanglingEvents() throws {
        var p = StudioProject()
        XCTAssertFalse(p.bindEvent(.wifiOnline,to:42))
        p.bindEvent(.wifiOnline,to:p.active)
        var data = try archive(p)
        func check() throws {
            let bytes = try PropertyListSerialization.data(fromPropertyList:data,format:.binary,options:0)
            XCTAssertThrowsError(try StudioProject(data:bytes))
        }
        data["version"] = 10
        try check()
        data["version"] = 11
        data["eventTargets"] = ["invalid":p.active]
        try check()
        data["eventTargets"] = [BoardEvent.voiceStarted.symbol:42]
        try check()
    }

    func testSimulationClearsOnlyMappedInput() {
        var p = StudioProject()
        let home = p.active
        p.newPage()
        p.page.layers = [PageLayer(control:PanelControl(.keypad))]
        var session = ControlSession()
        func enter() {
            _ = session.boardPress("1",page:p.active,mapping:p.smartLockKeys,approved:false)
            XCTAssertEqual(session.count,1)
        }
        enter()
        XCTAssertFalse(p.simulateEvent(.cardAccepted,session:&session))
        XCTAssertEqual(session.count,1)
        p.bindEvent(.cardRejected,to:p.active)
        XCTAssertTrue(p.simulateEvent(.cardRejected,session:&session))
        XCTAssertEqual(session.count,0)
        enter()
        p.bindEvent(.voiceFinished,to:home)
        XCTAssertTrue(p.simulateEvent(.voiceFinished,session:&session))
        XCTAssertEqual(p.active,home)
        XCTAssertEqual(session.count,0)
        p.resizePages(to:.portrait)
        XCTAssertFalse(p.simulateEvent(.voiceFinished,session:&session))
    }

    func testExportMatchesSymbolsAndTargets() throws {
        var p = StudioProject()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        p.bindEvent(.wifiOffline,to:p.active)
        _ = try p.exportRuntime(to:folder)
        let root = folder.appendingPathComponent("SmartLock")
        let data = try Data(contentsOf:root.appendingPathComponent("events.json"))
        let rows = try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [[String:Any]])
        XCTAssertEqual(rows.count,10)
        let header = try String(contentsOf:root.appendingPathComponent("ui_sl_events.h"),encoding:.utf8)
        let map = try String(contentsOf:root.appendingPathComponent("ui_sl_events.inc"),encoding:.utf8)
        for event in BoardEvent.allCases {
            XCTAssertTrue(header.contains("#define \(event.symbol) \(event.rawValue)u"))
            XCTAssertEqual(map.contains("case \(event.symbol):"),event == .wifiOffline)
        }
        XCTAssertEqual(rows.compactMap { $0["target"] as? UInt32 },[p.active])
    }
}
