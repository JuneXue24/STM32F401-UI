import XCTest
@testable import UIResourceCore

final class PageTests: XCTestCase {
    func testCompositeAndReopen() throws {
        var p = StudioProject()
        for c in [RGBA.red,RGBA.green] {
            try p.add(name:"tile", category:"image", kind:.image, raster:Raster(2,2,background:c))
            p.page.layers.append(PageLayer(try XCTUnwrap(p.assets.last)))
        }
        XCTAssertEqual(try p.pageAsset().raster.pixel(119,119),.green)
        p.page.layers.swapAt(0,1)
        XCTAssertEqual(try p.pageAsset().raster.pixel(119,119),.red)
        p.page.layers[1].visible = false
        p.page.layers[0].move(toX:-1,y:-1)
        p.page.layers[0].tint = 3
        let q = try StudioProject(data:p.encoded())
        let r = try q.pageAsset().raster
        XCTAssertEqual(r.pixel(0,0),.blue)
        XCTAssertEqual(r.pixel(1,0),.black)
        XCTAssertEqual(r.pixel(119,119),.black)
        XCTAssertEqual(q.page.layers.map(\.id),p.page.layers.map(\.id))
    }

    func testInkAndErase() throws {
        var p = StudioProject()
        p.page.stroke(from:(0,0),to:(239,239),color:1,size:3)
        p.page.stroke(from:(120,120),to:(120,120),color:0,size:1)
        let r = try StudioProject(data:p.encoded()).pageAsset().raster
        XCTAssertEqual(r.pixel(0,0),.white)
        XCTAssertEqual(r.pixel(239,239),.white)
        XCTAssertEqual(r.pixel(120,120),.black)
        p.page.showInk = false
        XCTAssertEqual(try p.pageAsset().raster.pixel(0,0),.black)
    }

    func testPageFormatAndBrokenReferences() throws {
        var p = StudioProject()
        let (d,m) = try Pack.build([p.pageAsset()])
        try Pack.verify(d)
        XCTAssertEqual(d.count,115264)
        XCTAssertEqual(m.entries.first?.format,3)
        let a = Asset(id:99999,name:"missing",category:"test",kind:.image,raster:Raster(1,1))
        p.page.layers.append(PageLayer(a))
        XCTAssertThrowsError(try p.encoded())
        XCTAssertThrowsError(try p.pageAsset())
        p.page.layers = [PageLayer(p.assets[0])]
        p.page.layers[0].width = Int.max
        XCTAssertThrowsError(try p.pageAsset())
    }
}
