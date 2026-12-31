import XCTest
@testable import UIResourceCore

final class CanvasTests: XCTestCase {
    func testMouseAnchorAfterPanning() {
        for panel in UIResourceCore.Display.allCases {
            var camera = CanvasCamera()
            camera.fit(panel,width:540,height:490)
            camera.pan(dx:-40,dy:15,panel:panel,width:540,height:490)
            let x = camera.pixel(215,horizontal:true,panel:panel,extent:540)
            let y = camera.pixel(350,horizontal:false,panel:panel,extent:490)
            for z in [2.5, 8, 16, 1, 0.5] {
                camera.magnify(to:z,x:215-270,y:350-245)
                XCTAssertEqual(camera.pixel(215,horizontal:true,panel:panel,extent:540),x,accuracy:1e-8)
                XCTAssertEqual(camera.pixel(350,horizontal:false,panel:panel,extent:490),y,accuracy:1e-8)
            }
        }
    }

    func testFitAndBounds() {
        var camera = CanvasCamera()
        camera.magnify(to:99)
        XCTAssertEqual(camera.zoom,16)
        camera.magnify(to:0)
        XCTAssertEqual(camera.zoom,0.25)
        camera.magnify(to:.nan)
        XCTAssertEqual(camera.zoom,0.25)
        camera.pan(dx:9999,dy:-9999,panel:.smartLock,width:200,height:200)
        XCTAssertEqual(camera.panX,106)
        XCTAssertEqual(camera.panY,-106)
        camera.fit(.landscape,width:664,height:504)
        XCTAssertEqual(camera.zoom,2)
        XCTAssertEqual(camera.panX,0)
        XCTAssertEqual(camera.panY,0)
        XCTAssertGreaterThanOrEqual(Double(camera.tickInterval)*camera.zoom,32)
    }

    func testGuidesBoundsAndDuplicates() {
        var guides = CanvasGuides()
        for n in [-1,0,320,321,320] { guides.place(n,vertical:true,panel:.landscape) }
        for n in [-1,240,241] { guides.place(n,vertical:false,panel:.landscape) }
        XCTAssertEqual(guides.x,[0,320])
        XCTAssertEqual(guides.y,[240])
    }

    private func fixture() throws -> StudioPage {
        let a = try XCTUnwrap(StudioProject().assets.first)
        var page = StudioPage()
        for (x,y) in [(20,20),(50,20),(50,80),(130,130)] {
            var layer = PageLayer(a)
            layer.x = x
            layer.y = y
            layer.width = 10
            layer.height = 10
            page.layers.append(layer)
        }
        return page
    }

    func testGroupGuideAndDistance() throws {
        var p = try fixture()
        var g = CanvasGuides()
        g.place(93,vertical:true,panel:p.display)
        let ids = Set(p.layers.prefix(2).map(\.id))
        // An exact match to the third layer wins over a guide three pixels away.
        XCTAssertEqual(p.arranged(ids,.move(30,0,snap:true),guides:g)?.layers[0].x,50)
        p.layers[2].x = 68
        let result = try XCTUnwrap(p.arranged(ids,.move(30,0,snap:true),guides:g))
        XCTAssertEqual(result.layers.prefix(2).map(\.x),[53,83])
        let metrics = try XCTUnwrap(DragMetrics(original:p,current:result,ids:ids,guides:g))
        XCTAssertEqual(metrics.dx,33)
        XCTAssertEqual(metrics.width,40)
        XCTAssertEqual(metrics.verticalGap,50)
        XCTAssertNil(metrics.horizontalGap)
        XCTAssertTrue(metrics.lines.x.contains(93))
        XCTAssertEqual(p.layers[0].x,20)
    }

    func testSingleGuideToleranceAndDisabledSnap() throws {
        var p = try fixture()
        p.layers.removeLast(3)
        var g = CanvasGuides()
        g.place(73,vertical:true,panel:p.display)
        for (dx,snap,x) in [(56,true,73),(57,true,77),(56,false,76),(50,true,68),(43,true,63)] {
            let result = try XCTUnwrap(p.arranged(p.visibleIDs,.move(dx,0,snap:snap),guides:g))
            XCTAssertEqual(result.layers[0].x,x)
        }
    }

    func testHiddenLayersIgnoredInMeasurements() throws {
        var p = try fixture()
        let ids: Set<UUID> = [p.layers[0].id]
        func measure(_ page: StudioPage) -> DragMetrics? {
            DragMetrics(original:page,current:page,ids:ids,guides:CanvasGuides())
        }
        XCTAssertEqual(measure(p)?.horizontalGap,20)
        p.layers[1].visible = false
        XCTAssertNil(measure(p)?.horizontalGap)
        XCTAssertNil(measure(p)?.verticalGap)
    }
}
