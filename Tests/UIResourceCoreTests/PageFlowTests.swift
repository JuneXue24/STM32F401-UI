import XCTest
@testable import UIResourceCore

final class PageFlowTests: XCTestCase {
    func testMoveKeepsSelectionAndPackButChangesSceneOrder() throws {
        var p = StudioProject()
        let first = p.active
        p.newPage()
        let second = p.active
        p.page.background = 8
        p.newPage()
        let third = p.active
        p.page.background = 9
        p.selectPage(second)
        let pages = try p.pageAssets()
        let original = try Pack.build(pages).0
        let compact = try Pack.compressed(pages).0
        XCTAssertTrue(p.movePage(first,onto:third))
        XCTAssertEqual(p.sheets.map(\.id),[second,third,first])
        XCTAssertTrue(p.movePage(third,onto:second))
        XCTAssertFalse(p.movePage(third,onto:third))
        XCTAssertFalse(p.movePage(0,onto:first))
        XCTAssertFalse(p.movePage(first,onto:0))
        let saved = try StudioProject(data:p.encoded())
        XCTAssertEqual(saved.active,second)
        XCTAssertEqual(saved.sheets.map(\.id),[third,second,first])
        XCTAssertEqual(saved.page.background,8)
        XCTAssertTrue(try Pack.build(saved.pageAssets()).0 == original)
        XCTAssertTrue(try Pack.compressed(saved.pageAssets()).0 == compact)
        let code = String(decoding:try saved.pageCode(header:false),as:UTF8.self)
        let rows = code.split(separator:"\n").filter { $0.hasPrefix("    {0x") }
        XCTAssertEqual(rows.count,3)
        for (row,id) in zip(rows,[third,second,first]) {
            XCTAssertTrue(row.hasPrefix(String(format:"    {0x%08Xu",id)))
        }
    }

    func testCopiedPageRoutesRemainDistinctAndDeleteClearsTargets() throws {
        var p = StudioProject()
        let first = p.active
        p.page.layers = [PageLayer(control:PanelControl(.keypad)),PageLayer(control:PanelControl(.progress))]
        p.newPage(copy:true)
        let second = p.active
        let routes = p.pageRoutes
        XCTAssertEqual(routes.count,2)
        XCTAssertNotEqual(routes[0].id,routes[1].id)
        XCTAssertTrue(p.setRoute(routes[0],to:second))
        XCTAssertTrue(p.setRoute(routes[1],to:first))
        XCTAssertFalse(p.setRoute(routes[1],to:0))
        p.page.layers[0].locked = true
        XCTAssertFalse(p.setRoute(routes[1],to:nil))
        XCTAssertTrue(p.movePage(second,onto:first))
        var saved = try StudioProject(data:p.encoded())
        XCTAssertEqual(saved.pageRoutes.compactMap(\.target),[first,second])
        saved.deletePage()
        XCTAssertEqual(saved.active,first)
        XCTAssertNil(saved.pageRoutes.first?.target)
        XCTAssertFalse(saved.setRoute(routes[1],to:first))
    }

    func testTemplatesAcrossPanels() throws {
        for screen in Display.allCases {
            var p = StudioProject()
            p.resizePages(to:screen)
            let original = p.active
            XCTAssertFalse(p.createFromTemplate(65))
            XCTAssertEqual(p.active,original)
            XCTAssertTrue(p.createFromTemplate(0x30001))
            let layer = try XCTUnwrap(p.page.layers.first)
            XCTAssertEqual(layer.width,min(screen.width,screen.height))
            XCTAssertEqual(layer.height,layer.width)
            XCTAssertEqual(2*layer.x+layer.width,screen.width)
            XCTAssertEqual(2*layer.y+layer.height,screen.height)
            XCTAssertEqual(p.title,"待机时钟")
            XCTAssertTrue(p.sheets[0].content.layers.isEmpty)
            XCTAssertNoThrow(try StudioProject(data:p.encoded()))
        }
    }

    func testFullProjectDoesNotOverwriteActivePage() {
        var p = StudioProject()
        for _ in 1..<32 { p.newPage() }
        let active = p.active
        XCTAssertFalse(p.canCreatePage)
        XCTAssertFalse(p.createFromTemplate(0x30000))
        XCTAssertEqual(p.active,active)
        XCTAssertTrue(p.page.layers.isEmpty)
        XCTAssertEqual(p.sheets.count,32)
    }
}
