import XCTest
@testable import UIResourceCore

final class BoardStudioTests: XCTestCase {
    func testReservedAndDisabledKeysRoundTrip() throws {
        var p = StudioProject()
        for _ in 0..<4 { p.page.layers.append(PageLayer(control:PanelControl(.button))) }
        p.page.layers[1].control?.boardKey = "1"
        p.page.layers[2].control?.boardKey = ""
        p.page.layers[3].control?.boardKey = "1"
        let data = try p.encoded()
        let copy = try StudioProject(data:data)
        XCTAssertEqual(copy.smartLockKeys.map(\.key),["2","1",nil,nil])
        p.page.layers[1].visible = false
        XCTAssertEqual(p.smartLockKeys.map(\.key),["2",nil,"1"])
        p.page.layers[3].visible = false
        XCTAssertEqual(p.smartLockKeys.map(\.key),["1",nil])
        var plist = try XCTUnwrap(PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any])
        XCTAssertEqual(plist["version"] as? Int,10)
        plist["version"] = 9
        let legacy = try PropertyListSerialization.data(fromPropertyList:plist,format:.binary,options:0)
        XCTAssertThrowsError(try StudioProject(data:legacy))
    }

    func testInvalidKeyCannotReachC() throws {
        var p = StudioProject()
        var c = PanelControl(.button)
        c.boardKey = "'"
        p.page.layers = [PageLayer(control:c)]
        XCTAssertThrowsError(try p.encoded())
        XCTAssertNil(p.smartLockKeys.first?.key)
        var keypad = PanelControl(.keypad)
        keypad.boardKey = "5"
        p.page.layers = [PageLayer(control:keypad)]
        XCTAssertThrowsError(try p.encoded())
    }

    func testBoardAndGeneratedMapAgree() throws {
        var p = StudioProject()
        let home = p.active
        p.newPage()
        var button = PanelControl(.button)
        button.target = home
        button.boardKey = "#"
        p.page.layers = [PageLayer(control:button)]
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        _ = try p.exportRuntime(to:folder)
        let map = try String(contentsOf:folder.appendingPathComponent("SmartLock/ui_smartlock_map.inc"),encoding:.utf8)
        XCTAssertTrue(map.contains("\(p.smartLockKeys[0].binding.symbol),'#'"))
        var session = ControlSession()
        XCTAssertNil(session.boardPress("1",page:p.active,mapping:p.smartLockKeys,approved:false))
        XCTAssertEqual(session.boardPress("#",page:p.active,mapping:p.smartLockKeys,approved:false),home)
    }

    func testPinLimitRetryDeleteAndVerify() {
        var p = StudioProject()
        var control = PanelControl(.keypad)
        control.target = p.active
        p.page.layers = [PageLayer(control:control)]
        let mapping = p.smartLockKeys
        var session = ControlSession()
        func press(_ key:String, _ approved:Bool = false) -> UInt32? {
            session.boardPress(key,page:p.active,mapping:mapping,approved:approved)
        }
        for _ in 0..<7 { XCTAssertNil(press("0")) }
        XCTAssertEqual(session.count,6)
        XCTAssertNil(press("*"))
        XCTAssertNil(press("#",true))
        XCTAssertEqual(session.count,5)
        XCTAssertNil(press("2"))
        XCTAssertNil(press("#"))
        XCTAssertEqual(session.count,0)
        for _ in 0..<6 { XCTAssertNil(press("8")) }
        XCTAssertEqual(press("#",true),p.active)
        XCTAssertEqual(session.count,0)
    }
}
