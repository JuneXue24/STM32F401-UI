import XCTest
@testable import UIResourceCore

final class LayerBrowserTests: XCTestCase {
    func testSearchRenamedLayersWithoutChangingOrder() throws {
        var p = StudioProject()
        let screen = try XCTUnwrap(p.assets.first { $0.name == "unlock_success" })
        var first = PageLayer(screen)
        first.label = "结果页"
        var second = PageLayer(text:LayerText("开锁成功"),x:0,y:0,width:100,height:24)
        second.label = "标题"
        p.page.layers = [first,second]
        let before = try p.page.render(p.assets)
        func entries(_ q:String) -> [LayerEntry] {
            p.page.layerEntries(assets:p.assets,filter:.all,query:q)
        }
        XCTAssertEqual(entries(" 开锁 ").map(\.id),[second.id,first.id])
        XCTAssertEqual(entries("UNLOCK").first?.title,"结果页")
        XCTAssertEqual(entries("标题").first?.id,second.id)
        XCTAssertEqual(entries("整屏模板").map(\.id),[first.id])
        XCTAssertEqual(p.page.layers.map(\.id),[first.id,second.id])
        XCTAssertTrue(try p.page.render(p.assets).bytes == before.bytes)
    }

    func testGroupVisibilityAndLocks() {
        var page = StudioPage()
        page.layers = ControlKind.allCases.map { PageLayer(control:PanelControl($0)) }
        let ids = page.layers.map(\.id)
        page.group(Set(ids.prefix(2)),together:true)
        page.setVisible(false,for:ids[0])
        page.setLocked(true,for:ids[2])
        func result(_ f:LayerFilter) -> [UUID] { page.layerEntries(assets:[],filter:f,query:"").map(\.id) }
        XCTAssertEqual(result(.hidden),[ids[1],ids[0]])
        XCTAssertEqual(result(.grouped),result(.hidden))
        XCTAssertEqual(result(.locked),[ids[2]])
        XCTAssertEqual(result(.visible),[ids[3],ids[2]])
        XCTAssertEqual(result(.all),Array(ids.reversed()))
    }

    func testControlArtMatchesDefaultLayer() throws {
        for kind in ControlKind.allCases {
            let control = PanelControl(kind)
            let layer = PageLayer(control:control)
            XCTAssertTrue(try control.thumbnail().bytes == layer.pixels([]).bytes)
        }
        var invalid = PanelControl(.button)
        invalid.accent = Int.max
        XCTAssertThrowsError(try invalid.thumbnail())
    }
}
