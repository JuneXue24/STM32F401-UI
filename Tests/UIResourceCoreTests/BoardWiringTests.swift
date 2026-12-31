import XCTest
@testable import UIResourceCore

final class BoardWiringTests: XCTestCase {
    func testControlAfterReorderAndStaleUpdate() throws {
        var p = StudioProject()
        let home = p.active
        p.page.layers = [PageLayer(control:PanelControl(.button)), PageLayer(control:PanelControl(.keypad))]
        let wire = try XCTUnwrap(p.boardWires(page:home).first)
        XCTAssertFalse(wire.assigned)
        p.page.layers.swapAt(0,1)
        p.newPage()
        let next = p.active
        p.movePage(next,onto:home)
        XCTAssertTrue(p.connect(wire,to:next))
        XCTAssertFalse(p.connect(wire,to:home))
        XCTAssertEqual(p.active,next)
        p.selectPage(home)
        XCTAssertEqual(p.page.layers[1].control?.target,next)
        XCTAssertNil(p.page.layers[0].control?.target)
    }

    func testLockedHiddenAndRemoved() throws {
        var p = StudioProject()
        p.page.layers = [PageLayer(control:PanelControl(.button))]
        let wire = try XCTUnwrap(p.boardWires(page:p.active).first)
        p.page.layers[0].locked = true
        XCTAssertFalse(p.connect(wire,to:p.active))
        p.page.layers[0].locked = false
        p.page.layers[0].visible = false
        XCTAssertTrue(p.boardWires(page:p.active).isEmpty)
        XCTAssertFalse(p.connect(wire,to:p.active))
        p.page.layers.removeAll()
        XCTAssertFalse(p.connect(wire,to:p.active))
    }

    func testHistoryAcrossKindsAndNewBranch() throws {
        var p = StudioProject()
        let home = p.active
        p.page.layers = [PageLayer(control:PanelControl(.button))]
        let control = p.boardWires(page:home)[0]
        let event = p.boardWires(page:nil)[0]
        p.newPage()
        let next = p.active
        var history = BoardWiringHistory()
        XCTAssertFalse(history.apply(control,to:0,in:&p))
        XCTAssertFalse(history.canUndo)
        XCTAssertTrue(history.apply(control,to:next,in:&p))
        XCTAssertTrue(history.apply(event,to:home,in:&p))
        XCTAssertEqual(history.replay(redo:false,in:&p),event.id)
        XCTAssertNil(p.eventTarget(.fingerMatch))
        XCTAssertEqual(history.replay(redo:false,in:&p),control.id)
        XCTAssertNil(p.boardWires(page:home)[0].target)
        XCTAssertEqual(history.replay(redo:true,in:&p),control.id)
        XCTAssertTrue(history.apply(event,to:next,in:&p))
        XCTAssertFalse(history.canRedo)
        XCTAssertEqual(p.boardFlow[0].fromHome?.count,0)
        let restored = try StudioProject(data:p.encoded())
        XCTAssertEqual(restored.boardWires(page:home)[0].target,next)
        XCTAssertEqual(restored.eventTarget(.fingerMatch),next)
    }

    func testDisconnectAndExportMatchPreview() throws {
        var p = StudioProject()
        let home = p.active
        p.newPage()
        let next = p.active
        p.page.layers = [PageLayer(control:PanelControl(.button))]
        XCTAssertTrue(p.connect(p.boardWires(page:next)[0],to:home))
        let event = try XCTUnwrap(p.boardWires(page:nil).first { $0.id == .event(.wifiOnline) })
        XCTAssertTrue(p.connect(event,to:next))
        XCTAssertTrue(p.boardFlow[1].requiresEvent)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        _ = try p.exportRuntime(to:folder)
        let map = try String(contentsOf:folder.appendingPathComponent("SmartLock/ui_sl_events.inc"),encoding:.utf8)
        XCTAssertTrue(map.contains("UI_SL_WIFI_ONLINE: return \(next)u;"))
        let actions = try String(contentsOf:folder.appendingPathComponent("ui_actions.c"),encoding:.utf8)
        XCTAssertTrue(actions.contains("{\(next)u,\(home)u,"))
        let current = try XCTUnwrap(p.boardWires(page:nil).first { $0.id == event.id })
        XCTAssertTrue(p.connect(current,to:nil))
        XCTAssertTrue(p.boardFlow[1].unreachable)
        p.resizePages(to:.portrait)
        XCTAssertTrue(p.boardWires(page:nil).isEmpty)
        XCTAssertFalse(p.connect(event,to:home))
    }
}
