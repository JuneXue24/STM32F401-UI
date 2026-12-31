import XCTest
@testable import UIResourceCore

final class BoardFlowTests: XCTestCase {
    private func button(_ target: UInt32?, key: String? = nil) -> PageLayer {
        var c = PanelControl(.button)
        c.target = target
        c.boardKey = key
        return PageLayer(control:c)
    }

    func testShortestPathsInCycleAndReorderedHome() {
        var p = StudioProject()
        let a = p.active
        p.newPage()
        let b = p.active
        p.newPage()
        let c = p.active
        p.page.layers = [button(a)]
        p.selectPage(b)
        p.page.layers = [button(c)]
        p.selectPage(a)
        p.page.layers = [button(b),button(c)]
        let pages = p.boardFlow
        XCTAssertEqual(pages.map(\.issueCount),[0,0,0])
        XCTAssertEqual(pages[2].fromHome?.map(\.trigger),["2"])
        XCTAssertEqual(pages[1].toHome?.map(\.trigger),["1","1"])
        XCTAssertTrue(p.movePage(b,onto:a))
        XCTAssertEqual(p.boardFlow.first?.id,b)
        XCTAssertEqual(p.boardFlow[1].fromHome?.count,2)
    }

    func testDisconnectedAndSelfLoop() {
        var p = StudioProject()
        p.newPage()
        let isolated = p.active
        p.page.layers = [button(isolated)]
        p.selectPage(p.sheets[0].id)
        p.page.layers = [button(isolated,key:""),button(nil),button(isolated)]
        p.page.layers[2].visible = false
        XCTAssertEqual(p.boardFlow.map(\.issueCount),[2,2])
        XCTAssertNil(p.boardFlow[1].fromHome)
        XCTAssertNil(p.boardFlow[1].toHome)
        p.page.layers[0].control?.boardKey = "#"
        XCTAssertEqual(p.boardFlow.map(\.issueCount),[1,1])
        XCTAssertEqual(p.boardFlow[1].fromHome?.first?.mask,0x0400)
    }

    func testKeypadExcludesButtonsAndRequiresApproval() {
        var p = StudioProject()
        let home = p.active
        p.newPage()
        let result = p.active
        p.page.layers = [button(home)]
        p.selectPage(home)
        var keypad = PanelControl(.keypad)
        keypad.target = result
        p.page.layers = [button(result),PageLayer(control:keypad)]
        XCTAssertNil(p.boardFlow[0].edges.first?.key)
        XCTAssertEqual(p.boardFlow[1].fromHome?.map(\.key),["keypad"])
        XCTAssertEqual(p.boardFlow[0].issueCount,1)
        p.resizePages(to:.portrait)
        XCTAssertTrue(p.boardFlow.isEmpty)
    }

    func testExportedTouchMasks() throws {
        var p = StudioProject()
        p.page.layers = SmartLockKey.buttons.map { button(p.active,key:$0) }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        _ = try p.exportRuntime(to:folder)
        let data = try Data(contentsOf:folder.appendingPathComponent("SmartLock/routes.json"))
        let pages = try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [[String:Any]])
        let edges = try XCTUnwrap(pages.first?["edges"] as? [[String:Any]])
        XCTAssertEqual(edges.compactMap { $0["mask"] as? Int },[8,16,256,4,32,512,1,128,2048,64,2,1024])
    }
}
