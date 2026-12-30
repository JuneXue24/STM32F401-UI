import XCTest
@testable import UIResourceCore

final class PlacementTests: XCTestCase {
    func testAlignment() throws {
        let source = try XCTUnwrap(StudioProject().assets.first)
        for screen in UIResourceCore.Display.allCases {
            var layer = PageLayer(source,display:screen)
            layer.width = 31
            layer.height = 22
            layer.align(.bottom,on:screen)
            layer.align(.right,on:screen)
            XCTAssertEqual(layer.x+31,screen.width)
            XCTAssertEqual(layer.y+22,screen.height)
            layer.align(.left,on:screen)
            layer.align(.top,on:screen)
            XCTAssertEqual(layer.x+layer.y,0)
            layer.x = (screen.width-31)/2+3
            layer.y = (screen.height-22)/2-3
            layer.snap(on:screen,near:[])
            XCTAssertEqual(layer.x,(screen.width-31)/2)
            XCTAssertEqual(layer.y,(screen.height-22)/2)
        }
    }

    func testPeerAndHiddenLayer() throws {
        let source = try XCTUnwrap(StudioProject().assets.first)
        var peer = PageLayer(source)
        peer.x = 40
        peer.y = 50
        peer.width = 20
        peer.height = 20
        var layer = PageLayer(source)
        layer.width = 20
        layer.height = 20
        layer.x = 62
        layer.y = 54
        peer.visible = false
        layer.snap(on:.smartLock,near:[peer])
        XCTAssertEqual(layer.x,62)
        peer.visible = true
        layer.snap(on:.smartLock,near:[peer,layer])
        XCTAssertEqual(layer.x,60)
        XCTAssertEqual(layer.y,54)
    }
}
