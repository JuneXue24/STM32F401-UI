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

extension BoardFlowTests {
    func testEventThenKeysAndIndependentKeyOnlyPaths() {
        var p = StudioProject()
        let home = p.active
        p.newPage()
        let first = p.active
        p.newPage()
        let second = p.active
        p.page.layers = [button(first),button(home)]
        p.selectPage(first)
        p.page.layers = [button(second,key:"#")]
        p.bindEvent(.cardAccepted,to:first)
        p.bindEvent(.fingerMatch,to:first)
        let graph = p.boardFlow
        XCTAssertEqual(graph[1].incomingEvents.map(\.symbol),["UI_SL_FINGER_MATCH","UI_SL_CARD_ACCEPTED"])
        XCTAssertTrue(graph[2].requiresEvent)
        XCTAssertNil(graph[2].fromHome)
        XCTAssertEqual(graph[2].viaEvent?.keys.map(\.trigger),["#"])
        XCTAssertEqual(graph[2].viaEvent?.destination,first)
        XCTAssertEqual(graph[2].issueCount,1)
        XCTAssertEqual(graph[2].combinedIssueCount,0)
        p.bindEvent(.wifiOnline,to:second)
        XCTAssertEqual(p.boardFlow[2].viaEvent?.symbol,"UI_SL_WIFI_ONLINE")
        XCTAssertEqual(p.boardFlow[2].viaEvent?.keys.count,0)
        p.selectPage(home)
        p.page.layers = [button(first)]
        XCTAssertNil(p.boardFlow[2].viaEvent)
        XCTAssertEqual(p.boardFlow[2].fromHome?.count,2)
    }

    func testExternalReturnIsConditionalAndTimeoutIsNotAnEntry() {
        var p = StudioProject()
        let home = p.active
        p.newPage()
        let detail = p.active
        p.page.layers = [button(detail)]
        p.bindEvent(.voiceFinished,to:home)
        let node = p.boardFlow[1]
        XCTAssertTrue(node.unreachable)
        XCTAssertTrue(node.needsExit)
        XCTAssertEqual(node.returnViaEvent?.symbol,"UI_SL_VOICE_FINISHED")
        XCTAssertEqual(node.combinedIssueCount,2)
        p.setHomeDelay(15)
        XCTAssertEqual(p.boardFlow[1].combinedIssueCount,1)
        XCTAssertEqual(p.boardFlow[1].automaticReturnSeconds,15)
        XCTAssertNil(p.boardFlow[0].automaticReturnSeconds)
        p.bindEvent(.cardRejected,to:detail)
        XCTAssertEqual(p.boardFlow[1].combinedIssueCount,0)
        XCTAssertEqual(p.boardFlow[1].issueCount,2)
        p.deletePage()
        XCTAssertEqual(p.boardFlow.count,1)
        XCTAssertEqual(p.boardFlow[0].incomingEvents.count,1)
    }

    func testEventPathCannotCrossHiddenOrUnassignedButtons() {
        var p = StudioProject()
        p.newPage()
        let entry = p.active
        p.newPage()
        let target = p.active
        p.selectPage(entry)
        p.bindEvent(.wifiOffline,to:entry)
        p.page.layers = [button(target,key:""),button(target)]
        p.page.layers[1].visible = false
        XCTAssertTrue(p.boardFlow[2].unreachable)
        XCTAssertEqual(p.boardFlow[1].combinedIssueCount,2)
        p.page.layers[1].visible = true
        XCTAssertEqual(p.boardFlow[2].viaEvent?.keys.count,1)
    }

    func testEventExportRetainsKeyOnlySemantics() throws {
        var p = StudioProject()
        p.newPage()
        p.bindEvent(.wifiOnline,to:p.active)
        p.setHomeDelay(30)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        _ = try p.exportRuntime(to:folder)
        let data = try Data(contentsOf:folder.appendingPathComponent("SmartLock/routes.json"))
        let pages = try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [[String:Any]])
        XCTAssertNil(pages[1]["fromHome"])
        XCTAssertNil(pages[1]["toHome"])
        XCTAssertEqual(pages[1]["automaticReturnSeconds"] as? Int,30)
        XCTAssertEqual((pages[1]["viaEvent"] as? [String:Any])?["symbol"] as? String,"UI_SL_WIFI_ONLINE")
    }
}
