import XCTest
@testable import UIResourceCore

final class TextLayoutTests: XCTestCase {
    func testWrapSpacingAndExplicitBreaks() throws {
        var text = LayerText("开锁\n成功")
        let assets = StudioProject.defaults
        XCTAssertEqual(try text.layout(assets,width:48,height:50).lines,2)
        XCTAssertFalse(try text.layout(assets,width:48,height:50).overflow)
        XCTAssertTrue(try text.layout(assets,width:48,height:49).overflow)
        text.spacing = 1
        XCTAssertEqual(try text.layout(assets,width:48,height:50).lines,4)
        text.content = "开\n\n锁"
        XCTAssertEqual(try text.layout(assets,width:48,height:100).lines,3)
    }

    func testFaceAlignmentWeightAndSubset() throws {
        var p = StudioProject()
        let id = try p.setGlyph("A",font:"Test",size:8,raster:Raster(4,8,background:.white),advance:4)
        var t = LayerText("A")
        t.slot = 0
        t.size = 8
        t.bold = true
        t.edge = .right
        let r = try t.layout(p.assets,width:12,height:8).image
        XCTAssertEqual(r.pixel(6,0),.clear)
        XCTAssertEqual(r.pixel(7,0),.white)
        XCTAssertEqual(r.pixel(11,0),.white)
        p.page.layers = [PageLayer(text:t,x:0,y:0,width:12,height:8)]
        p.newPage()
        p.page.layers = [PageLayer(text:LayerText("AA"),x:0,y:0,width:80,height:24)]
        let saved = try StudioProject(data:p.encoded())
        XCTAssertEqual(saved.textGlyphIDs,[id,65])
        t.content = "ABBA"
        XCTAssertEqual(t.missing(in:p.assets),"B")
    }

    func testInvalidAndDowngradedText() throws {
        var p = StudioProject()
        var t = LayerText("开锁")
        p.page.layers = [PageLayer(text:t,x:0,y:0,width:48,height:24)]
        var plist = try XCTUnwrap(PropertyListSerialization.propertyList(from:p.encoded(),format:nil) as? [String:Any])
        XCTAssertEqual(plist["version"] as? Int,8)
        plist["version"] = 7
        let bytes = try PropertyListSerialization.data(fromPropertyList:plist,format:.binary,options:0)
        XCTAssertThrowsError(try StudioProject(data:bytes))
        t.slot = Int.max
        XCTAssertThrowsError(try t.layout(p.assets,width:20,height:20))
        for value in ["", "  ", "a\tb", "🧪",String(repeating:"A",count:1025)] {
            p.page.layers[0].text = LayerText(value)
            XCTAssertThrowsError(try p.encoded())
        }
        p.page.layers[0].text = LayerText("A")
        p.page.layers[0].shape = ShapeStyle(.circle)
        XCTAssertThrowsError(try p.encoded())
    }

    func testFitAndPackAcrossPanels() throws {
        var original = StudioProject()
        original.page.layers = [PageLayer(text:LayerText("开锁成功"),x:8,y:16,width:96,height:24)]
        let native = try original.page.layers[0].pixels(original.assets)
        for screen in Display.allCases {
            var p = original
            p.resizePages(to:screen)
            let l = p.page.layers[0]
            XCTAssertEqual(try l.pixels(p.assets).bytes,native.resized(l.width,l.height).bytes)
            let saved = try StudioProject(data:p.encoded())
            let before = try Pack.build(p.pageAssets()).0
            let after = try Pack.build(saved.pageAssets()).0
            XCTAssertTrue(before == after)
            XCTAssertEqual(before.count,p.pageBytes)
        }
    }
}
