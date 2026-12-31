import XCTest
@testable import UIResourceCore

final class ShapeTests: XCTestCase {
    private func version(_ data: Data) throws -> Int {
        let dict = try XCTUnwrap(PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any])
        return try XCTUnwrap(dict["version"] as? Int)
    }

    func testLegacyAndShapeRoundTrip() throws {
        for panel in UIResourceCore.Display.allCases {
            var p = StudioProject()
            p.resizePages(to:panel)
            XCTAssertLessThan(try version(p.encoded()),7)
            for (i,kind) in ShapeKind.allCases.enumerated() {
                _ = try XCTUnwrap(p.page.addShape(ShapeStyle(kind,fill:3),from:(i*10,5),to:(i*10+20,40)))
            }
            let data = try p.encoded()
            XCTAssertEqual(try version(data),7)
            let q = try StudioProject(data:data)
            XCTAssertEqual(q.display,panel)
            XCTAssertEqual(q.page.layers.compactMap { $0.shape?.kind },ShapeKind.allCases)
            XCTAssertEqual(try q.page.render(q.assets).bytes,try p.page.render(p.assets).bytes)
            XCTAssertEqual(try Pack.build(q.pageAssets()).0,try Pack.build(p.pageAssets()).0)
        }
    }

    func testRectanglesAndCorners() throws {
        var page = StudioPage()
        page.addShape(ShapeStyle(.rectangle,outline:5,fill:3,thickness:2),from:(9,9),to:(0,0))
        let image = try page.render([])
        XCTAssertEqual(image.pixel(1,1),.red)
        XCTAssertEqual(image.pixel(2,2),.blue)
        XCTAssertEqual(image.pixel(9,9),.red)
        XCTAssertEqual(image.pixel(10,10),.black)
        let rounded = ShapeStyle(.rounded,outline:1,radius:5).render(width:10,height:10)
        XCTAssertEqual(rounded.pixel(0,0),.clear)
        XCTAssertEqual(rounded.pixel(4,0),.white)
        XCTAssertEqual(rounded.pixel(4,4),.clear)
    }

    func testEllipseCircleAndPolygon() throws {
        var page = StudioPage()
        page.addShape(ShapeStyle(.circle,fill:4),from:(50,50),to:(10,30))
        let l = try XCTUnwrap(page.layers.first)
        XCTAssertEqual(l.width,21)
        XCTAssertEqual(l.x,30)
        for kind in [ShapeKind.circle,.ellipse,.polygon] {
            let r = ShapeStyle(kind,outline:0,fill:4).render(width:31,height:25)
            XCTAssertEqual(r.pixel(15,12),.green)
            XCTAssertEqual(r.pixel(0,0),.clear)
        }
    }

    func testGradient() {
        var s = ShapeStyle(.rectangle,outline:0,fill:2)
        s.gradientEnd = 1
        let v = s.render(width:3,height:3)
        XCTAssertEqual(v.pixel(0,0),.black)
        XCTAssertEqual(v.pixel(2,2),.white)
        XCTAssertEqual(v.pixel(1,1),RGBA(128,128,128))
        s.vertical = false
        XCTAssertEqual(s.render(width:3,height:3).pixel(2,0),.white)
    }

    func testDirectionalLinesAndArrows() throws {
        for kind in [ShapeKind.line,.arrow] {
            for end in [(0,0),(319,239),(0,120),(150,239),(150,120)] {
                var page = StudioPage(display:.landscape)
                page.addShape(ShapeStyle(kind,outline:5),from:(150,120),to:end)
                let r = try page.render([])
                XCTAssertEqual(r.pixel(150,120),.red)
                XCTAssertEqual(r.pixel(end.0,end.1),.red)
            }
        }
    }

    func testBucketAndSample() throws {
        var page = StudioPage(display:.landscape)
        page.stroke(from:(20,0),to:(20,239),color:1,size:1)
        page.floodInk(x:0,y:0,color:4)
        XCTAssertEqual(try page.sampleInk(at:(19,239),assets:[]),4)
        XCTAssertEqual(try page.sampleInk(at:(20,1),assets:[]),1)
        XCTAssertEqual(try page.sampleInk(at:(21,0),assets:[]),2)
        page.floodInk(x:319,y:239,color:5)
        XCTAssertEqual(try page.sampleInk(at:(319,239),assets:[]),5)
        page.showInk = false
        XCTAssertEqual(try page.sampleInk(at:(319,239),assets:[]),2)
        XCTAssertThrowsError(try page.sampleInk(at:(320,0),assets:[]))
    }

    func testStrokeExpansionKeepsEndpoints() throws {
        var page = StudioPage()
        page.addShape(ShapeStyle(.line,outline:5),from:(80,50),to:(10,50))
        var style = try XCTUnwrap(page.layers[0].shape)
        for thickness in [7,2,15,1] {
            style.thickness = thickness
            page.layers[0].restyle(style,on:page.display)
            let r = try page.render([])
            XCTAssertEqual(r.pixel(10,50),.red)
            XCTAssertEqual(r.pixel(80,50),.red)
            XCTAssertEqual((0..<100).filter { r.pixel(40,$0) == .red }.count,thickness)
        }
    }

    func testInvalidStylesAndLimits() throws {
        var page = StudioPage()
        XCTAssertNil(page.addShape(ShapeStyle(.line,outline:0),from:(0,0),to:(1,1)))
        XCTAssertNil(page.addShape(ShapeStyle(.rectangle,fill:10),from:(0,0),to:(1,1)))
        XCTAssertNil(page.addShape(ShapeStyle(.ellipse),from:(-1,0),to:(1,1)))
        for _ in 0..<64 { page.addShape(ShapeStyle(.line),from:(0,0),to:(1,1)) }
        XCTAssertNil(page.addShape(ShapeStyle(.line),from:(0,0),to:(1,1)))
        page.layers[0].shape?.thickness = 99
        XCTAssertThrowsError(try page.render([]))
    }
}

final class ShapePaintTests: XCTestCase {
    func testBatchPreservesGeometryAndSkipsUnavailableLayers() throws {
        var p = StudioProject()
        var polygon = ShapeStyle(.polygon,fill:4)
        polygon.sides = 9
        for kind in [polygon,ShapeStyle(.rounded,radius:13),ShapeStyle(.circle),ShapeStyle(.ellipse)] {
            _ = try XCTUnwrap(p.page.addShape(kind,from:(10,12),to:(70,80)))
        }
        p.page.layers[2].locked = true
        p.page.layers[3].visible = false
        p.page.layers.append(PageLayer(try XCTUnwrap(p.assets.first)))
        var paint = ShapeStyle(.rectangle,outline:0,fill:5)
        paint.gradientEnd = 9
        paint.vertical = false
        let ids = Set(p.page.layers.map(\.id))
        XCTAssertEqual(p.page.applyPaint(paint,to:ids),2)
        XCTAssertEqual(p.page.applyPaint(paint,to:ids),0)
        let saved = try StudioProject(data:p.encoded())
        let layers = saved.page.layers
        XCTAssertEqual(layers[0].shape?.sides,9)
        XCTAssertEqual(layers[1].shape?.radius,13)
        XCTAssertEqual(layers[0].shape?.gradientEnd,9)
        XCTAssertEqual(layers[1].shape?.vertical,false)
        XCTAssertEqual(layers[2].shape?.fill,0)
        XCTAssertEqual(layers[3].shape?.fill,0)
        XCTAssertNil(layers[4].shape)
    }

    func testArrowPaintAndReverse() throws {
        var page = StudioPage()
        let id = try XCTUnwrap(page.addShape(ShapeStyle(.arrow),from:(80,70),to:(25,30)))
        let paint = ShapeStyle(.circle,outline:0,fill:7,thickness:4)
        XCTAssertEqual(page.applyPaint(paint,to:[id]),1)
        var arrow = try XCTUnwrap(page.layers.first?.shape)
        XCTAssertEqual(arrow.outline,7)
        XCTAssertTrue(arrow.reverseX && arrow.reverseY)
        arrow.reverseDirection()
        XCTAssertFalse(arrow.reverseX || arrow.reverseY)
        var target = ShapeStyle(.rounded,fill:3)
        target.gradientEnd = 4
        target = target.painted(from:arrow)
        XCTAssertEqual(target.fill,3)
        target.reverseDirection()
        XCTAssertEqual(target.fill,4)
        XCTAssertEqual(target.gradientEnd,3)
    }

    func testAllPaintPairsRemainValid() {
        for kind in ShapeKind.allCases {
            for source in ShapeKind.allCases {
                let paint = ShapeStyle(source,outline:source.closed ? 0 : 1,fill:4)
                XCTAssertTrue(ShapeStyle(kind).painted(from:paint).valid)
            }
        }
    }
}
