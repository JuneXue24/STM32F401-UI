import XCTest
@testable import UIResourceCore

final class GroupTests: XCTestCase {
    private let asset = Asset(id: 1, name: "A", category: "test", kind: .icon,
                              raster: Raster(10, 10, background: .white))
    private func sample(_ panel: UIResourceCore.Display = .smartLock) -> StudioPage {
        var page = StudioPage(display: panel)
        for n in [0, 20, 61] {
            var l = PageLayer(asset, display: panel)
            l.x = n
            l.y = n
            page.layers.append(l)
        }
        return page
    }

    func testBoxEdgesAndVisibility() {
        var page = sample()
        page.layers[1].visible = false
        XCTAssertEqual(page.layersInBox(x1:61,y1:61,x2:-10,y2:-10), [page.layers[0].id])
        XCTAssertTrue(page.layersInBox(x1:10,y1:10,x2:10,y2:80).isEmpty)
        XCTAssertEqual(page.layersInBox(x1:9.5,y1:9.5,x2:61.5,y2:61.5), page.visibleIDs)
    }

    func testRigidMovementOnAllPanels() throws {
        for display in UIResourceCore.Display.allCases {
            let p = sample(display)
            let q = try XCTUnwrap(p.arranged(p.visibleIDs, .move(Int.max, Int.min, snap:false)))
            XCTAssertEqual(q.layers.last?.x, display.width-1)
            XCTAssertEqual(q.layers[0].y, -9)
            XCTAssertEqual(q.layers[2].x-q.layers[0].x, 61)
            XCTAssertEqual(q.layers[2].y-q.layers[0].y, 61)
            try q.validate(assets:[asset])
        }
    }

    func testSnapAsUnit() throws {
        let p = sample()
        let ids = Set(p.layers.prefix(2).map(\.id))
        for (delta, expected) in [(3,0),(4,4),(29,31)] {
            let moved = try XCTUnwrap(p.arranged(ids,.move(delta,0,snap:true)))
            XCTAssertEqual(moved.layers.map(\.x), [expected,expected+20,61])
        }
        XCTAssertEqual(p.arranged(ids,.move(3,0,snap:false))?.layers[0].x,3)
    }

    func testAlignmentAndPartialClipping() throws {
        var p = sample()
        p.layers[1].width = 12
        for edge in LayerPlacement.allCases {
            let result = try XCTUnwrap(p.arranged(p.visibleIDs,.align(edge)))
            try result.validate(assets:[asset])
        }
        XCTAssertEqual(p.arranged(p.visibleIDs,.align(.right))?.layers.map(\.x),[61,59,61])
        p.layers[0].x = -9
        p.layers[1].width = 7
        XCTAssertNil(p.arranged(p.visibleIDs,.align(.left)))
    }

    func testSpacingAndZOrder() throws {
        var p = sample()
        p.layers[1].width = 14
        p.layers.swapAt(0,2)
        let h = try XCTUnwrap(p.arranged(p.visibleIDs,.distribute(horizontal:true)))
        XCTAssertEqual(h.layers.map(\.id), p.layers.map(\.id))
        XCTAssertEqual(h.layers.map(\.x),[61,29,0])
        let v = try XCTUnwrap(p.arranged(p.visibleIDs,.distribute(horizontal:false)))
        XCTAssertEqual(v.layers.map(\.y),[61,31,0])
        p.layers[0].x = 21
        XCTAssertEqual(p.arranged(p.visibleIDs,.distribute(horizontal:true))?.layers.map(\.x),[24,10,0])
        p.layers[1].x = 19
        XCTAssertNil(p.arranged(p.visibleIDs,.distribute(horizontal:true)))
        XCTAssertNil(p.arranged(Set(p.layers.prefix(2).map(\.id)),.distribute(horizontal:true)))
    }
}
