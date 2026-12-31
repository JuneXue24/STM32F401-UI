import XCTest
@testable import UIResourceCore

final class FieldAlignmentTests: XCTestCase {
    func testDisplayEdgesAndCenters() throws {
        for display in Display.allCases {
            var page = StudioPage(display:display)
            page.fields[0] = LiveField(enabled:true,x:7,y:13,width:51,height:17,color:5)
            for (edge,x,y) in [(LayerPlacement.left,0,13),(.centerX,(display.width-51)/2,13),
                               (.right,display.width-51,13),(.top,7,0),
                               (.centerY,7,(display.height-17)/2),(.bottom,7,display.height-17)] {
                let next = try XCTUnwrap(page.aligningField(0,to:edge))
                let box = next.fields[0]
                XCTAssertEqual([box.x,box.y,box.width,box.height,box.color],[x,y,51,17,5])
                XCTAssertTrue(box.fits(display))
                XCTAssertNil(next.aligningField(0,to:edge))
            }
        }
    }

    func testReferenceAndUnchangedPeer() throws {
        var page = StudioPage()
        page.fields[0] = LiveField(enabled:true,x:10,y:10,width:50,height:14)
        page.fields[1] = LiveField(enabled:true,x:100,y:120,width:30,height:20)
        for (edge,x,y) in [(LayerPlacement.left,100,10),(.centerX,90,10),(.right,80,10),
                           (.top,10,120),(.centerY,10,123),(.bottom,10,126)] {
            let next = try XCTUnwrap(page.aligningField(0,to:edge,reference:1))
            XCTAssertEqual([next.fields[0].x,next.fields[0].y],[x,y])
            XCTAssertEqual([next.fields[1].x,next.fields[1].y],[100,120])
        }
    }

    func testRejectInvalidAndOffscreen() {
        var page = StudioPage()
        page.fields[0] = LiveField(enabled:true,x:80,y:70,width:90,height:50)
        page.fields[1] = LiveField(enabled:true,x:0,y:0,width:20,height:20)
        XCTAssertNil(page.aligningField(0,to:.right,reference:1))
        XCTAssertNil(page.aligningField(0,to:.centerY,reference:1))
        for index in [-1,0,2,4] {
            XCTAssertNil(page.aligningField(0,to:.left,reference:index))
        }
        XCTAssertNil(page.aligningField(4,to:.top))
        XCTAssertNil(page.aligningField(2,to:.top))
    }
}
