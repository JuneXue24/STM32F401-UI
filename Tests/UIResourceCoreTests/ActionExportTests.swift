import XCTest
@testable import UIResourceCore

final class ActionExportTests: XCTestCase {
    func testBindingsIgnoreHiddenAndKeepLockedControls() throws {
        var p = StudioProject()
        var trigger = PageLayer(control:PanelControl(.button))
        trigger.locked = true
        trigger.label = "引号\"\n#error"
        p.page.layers = [trigger,PageLayer(control:PanelControl(.pin)),PageLayer(control:PanelControl(.keypad))]
        p.page.layers[2].visible = false
        p.newPage(copy:true)
        let bindings = p.actionBindings
        XCTAssertEqual(bindings.map(\.action),[1,65])
        XCTAssertEqual(Set(bindings.map(\.symbol)).count,2)
        p.movePage(p.active,onto:p.sheets[0].id)
        XCTAssertEqual(p.actionBindings.map(\.action),[1,65])
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        _ = try p.exportRuntime(to:dir)
        for name in ["ui_actions.c","ui_bindings.h","ui_actions.h","ui_actions_impl.inc"] {
            let text = try String(contentsOf:dir.appendingPathComponent(name),encoding:.utf8)
            XCTAssertFalse(text.contains("#error"))
        }
        let data = try Data(contentsOf:dir.appendingPathComponent("ui_actions.json"))
        let rows = try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [[String:Any]])
        XCTAssertEqual(rows.first?["label"] as? String,trigger.label)
        XCTAssertEqual(rows.first?["symbol"] as? String,"UI_ACTION_03000000_01")
    }

    func testRejectDanglingActionWithoutPublishingPartialKit() throws {
        var p = StudioProject()
        var c = PanelControl(.button)
        c.target = 123
        p.page.layers = [PageLayer(control:c)]
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        XCTAssertThrowsError(try p.exportRuntime(to:dir))
        XCTAssertFalse(FileManager.default.fileExists(atPath:dir.path))
    }

    func testActionCapacityAndBounds() throws {
        var p = StudioProject()
        for _ in 0..<64 { p.page.layers.append(PageLayer(control:PanelControl(.button))) }
        for _ in 1..<32 { p.newPage(copy:true) }
        let actions = p.actionBindings
        XCTAssertEqual(actions.count,2048)
        XCTAssertEqual(Set(actions.map(\.action)).count,2048)
        XCTAssertEqual(actions.last?.action,2048)
        XCTAssertEqual(actions.last?.symbol,"UI_ACTION_0300001F_64")
    }
}
