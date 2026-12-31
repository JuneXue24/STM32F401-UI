import XCTest
@testable import UIResourceCore

final class ResourceLibraryTests: XCTestCase {
    func testShelvesIncludeEveryAssetOnce() throws {
        var p = StudioProject()
        try p.add(name:"图样",category:"其他素材",kind:.image,raster:Raster(4,4))
        let lib = ResourceLibrary(p.assets,category:ResourceLibrary.home,query:"  ",selected:[])
        XCTAssertTrue(lib.shelves)
        XCTAssertEqual(lib.categories.first,"整屏模板")
        XCTAssertTrue(lib.categories.contains("其他素材"))
        XCTAssertEqual(lib.items.map(\.id).sorted(),p.assets.map(\.id).sorted())
    }

    func testSearchTitlesNamesAndHex() {
        func matches(_ query:String,_ category:String = ResourceLibrary.home) -> [Asset] {
            ResourceLibrary(StudioProject.defaults,category:category,query:query,selected:[]).items
        }
        XCTAssertEqual(matches("  开锁成功 ").first?.name,"unlock_success")
        XCTAssertEqual(matches("Unlock_Success").first?.libraryTitle,"开锁成功")
        XCTAssertEqual(matches("0X00030000").map(\.name),["boot"])
        XCTAssertEqual(matches("锁","中文常用字库").first?.libraryTitle,"锁")
        XCTAssertTrue(matches("0x30000","UI 控件").isEmpty)
        XCTAssertEqual(matches("0x20").first?.libraryTitle,"空格")
    }

    func testSelectionIsExplicitEvenWhenExportDefaultsToAll() {
        var p = StudioProject()
        func queue() -> [UInt32] {
            ResourceLibrary(p.assets,category:ResourceLibrary.queue,query:"",selected:p.selected).items.map(\.id)
        }
        XCTAssertTrue(queue().isEmpty)
        XCTAssertFalse(p.chosen.isEmpty)
        p.selected = [0x30000,65]
        XCTAssertEqual(queue(),p.chosen.map(\.id))
        p.selected.remove(65)
        XCTAssertEqual(queue(),[0x30000])
    }

    func testCustomFontKeepsScalarForSearch() throws {
        var p = StudioProject()
        let id = try p.setGlyph("锁",font:"Example",size:16,raster:Raster(16,16),advance:16)
        let before = try p.encoded()
        let lib = ResourceLibrary(p.assets,category:"Unicode 字库",query:"锁",selected:[])
        XCTAssertEqual(lib.items.map(\.id),[id])
        let restored = try StudioProject(data:before)
        XCTAssertEqual(restored.assets.last?.name,p.assets.last?.name)
    }
}
