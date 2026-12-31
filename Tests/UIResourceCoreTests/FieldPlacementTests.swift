import XCTest
@testable import UIResourceCore

final class FieldPlacementTests: XCTestCase {
    private func example(_ screen: Display = .smartLock) -> StudioPage {
        var page = StudioPage(display:screen)
        page.fields[0] = LiveField(enabled:true,x:20,y:20,width:60,height:20)
        return page
    }

    func testHitPriorityAndResizeGrip() {
        var p = example()
        p.fields[1] = p.fields[0]
        for z in [0.25,0.5,1,2.29,4,16] {
            XCTAssertEqual(p.fieldHit(x:20*z,y:20*z,zoom:z,selected:0),FieldDrag(index:0))
            XCTAssertEqual(p.fieldHit(x:40*z,y:30*z,zoom:z,selected:3),FieldDrag(index:1))
            XCTAssertEqual(p.fieldHit(x:79.9*z,y:39.9*z,zoom:z,selected:1),FieldDrag(index:1,resizing:true))
            XCTAssertNil(p.fieldHit(x:80*z,y:30*z,zoom:z,selected:0))
            XCTAssertNil(p.fieldHit(x:40*z,y:40*z,zoom:z,selected:0))
        }
        p.fields[1].enabled = false
        XCTAssertEqual(p.fieldHit(x:79,y:39,zoom:1,selected:1),FieldDrag(index:0))
        XCTAssertNil(p.fieldHit(x:20,y:20,zoom:0,selected:0))
    }

    func testLimitsAndNoOp() throws {
        let move = FieldDrag(index:0), resize = FieldDrag(index:0,resizing:true)
        for panel in Display.allCases {
            let p = example(panel)
            let corner = try XCTUnwrap(p.placingField(move,dx:Int.max,dy:Int.max))
            XCTAssertEqual(corner.fields[0].x,panel.width-60)
            XCTAssertEqual(corner.fields[0].y,panel.height-20)
            XCTAssertNil(corner.placingField(move,dx:1,dy:1))
            XCTAssertNil(corner.placingField(resize,dx:1,dy:1))
            let large = try XCTUnwrap(p.placingField(resize,dx:999,dy:999))
            XCTAssertEqual(large.fields[0].width,panel.width-20)
            XCTAssertEqual(large.fields[0].height,panel.height-20)
            let tiny = try XCTUnwrap(p.placingField(resize,dx:Int.min,dy:Int.min))
            XCTAssertEqual(tiny.fields[0].width,1)
            XCTAssertEqual(tiny.fields[0].height,1)
            XCTAssertTrue(tiny.fields[0].fits(panel))
            XCTAssertNil(p.placingField(move,dx:0,dy:0,snap:true))
            XCTAssertNil(p.placingField(FieldDrag(index:1),dx:1,dy:1))
            XCTAssertNil(p.placingField(FieldDrag(index:-1),dx:1,dy:1))
        }
    }

    func testSnapAndAxisIsolation() {
        var p = example()
        let move = FieldDrag(index:0)
        var guides = CanvasGuides()
        guides.x = [50]
        guides.y = [21]
        XCTAssertEqual(p.placingField(move,dx:27,dy:0,snap:true,guides:guides)?.fields[0].x,50)
        XCTAssertEqual(p.placingField(move,dx:27,dy:0,snap:true,guides:guides)?.fields[0].y,20)
        XCTAssertEqual(p.placingField(move,dx:26,dy:0,snap:true,guides:guides)?.fields[0].x,46)
        XCTAssertEqual(p.placingField(move,dx:27,dy:0,guides:guides)?.fields[0].x,47)
        p.fields[1] = LiveField(enabled:true,x:110,y:80,width:40,height:20)
        XCTAssertEqual(p.placingField(move,dx:27,dy:0,snap:true)?.fields[0].x,50)
        p.fields[1].enabled = false
        XCTAssertEqual(p.placingField(move,dx:27,dy:0,snap:true)?.fields[0].x,47)
    }

    func testExamplePersistenceAndStaticPixels() throws {
        let root = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        for name in ["LiveDoor","WideDoor"] {
            var p = try StudioProject(data:Data(contentsOf:root.appendingPathComponent("Examples/\(name).uifstudio")))
            let before = try p.page.render(p.assets)
            let index = try XCTUnwrap(p.page.fields.firstIndex(where:{ $0.enabled }))
            let box = p.page.fields[index]
            let next = try XCTUnwrap(p.page.placingField(FieldDrag(index:index),dx:box.x > 0 ? -1 : 1,dy:0))
            p.page = next
            let saved = try StudioProject(data:p.encoded())
            XCTAssertEqual(saved.page.fields[index].x,next.fields[index].x)
            XCTAssertTrue(try saved.page.render(saved.assets).bytes == before.bytes)
        }
    }
}
