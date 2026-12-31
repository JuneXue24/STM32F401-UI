import XCTest
@testable import UIResourceCore

final class ControlTests: XCTestCase {
    func testKeypadSequenceAcrossDisplays() throws {
        for display in Display.allCases {
            var p = StudioProject()
            p.resizePages(to:display)
            p.newPage()
            var pad = PanelControl(.keypad)
            pad.target = p.active
            p.selectPage(p.sheets[0].id)
            let layer = PageLayer(control:pad,display:display)
            p.page.layers = [layer]
            var session = ControlSession()
            func tap(_ n:Int) -> UInt32? {
                let x = layer.x+(n%3*2+1)*layer.width/6
                let y = layer.y+(n/3*2+1)*layer.height/8
                let hit = p.page.controlHit(x:x,y:y,assets:p.assets)
                XCTAssertEqual(hit?.key,n)
                session.pressed = hit
                return session.release(hit,on:p.page)
            }
            XCTAssertNil(tap(9))
            XCTAssertEqual(session.count,0)
            XCTAssertNil(tap(11))
            for i in 0...8 { XCTAssertNil(tap(i)) }
            XCTAssertEqual(session.count,6)
            XCTAssertNil(tap(9))
            XCTAssertNil(tap(11))
            XCTAssertNil(tap(10))
            XCTAssertEqual(tap(11),pad.target)
            XCTAssertEqual(session.count,0)
            XCTAssertNil(session.pressed)
        }
    }

    func testHitMaskAndCancelledRelease() throws {
        var p = StudioProject()
        let pad = PageLayer(control:PanelControl(.keypad))
        p.page.layers = [pad]
        func hit(_ x:Int) -> ControlHit? { p.page.controlHit(x:pad.x+x,y:pad.y+16,assets:p.assets) }
        XCTAssertNil(hit(64))
        var session = ControlSession()
        session.pressed = try XCTUnwrap(hit(32))
        let before = try p.page.render(p.assets)
        XCTAssertFalse(try p.page.preview(p.assets,values:nil,session:session).image.bytes == before.bytes)
        XCTAssertNil(session.release(hit(96),on:p.page))
        XCTAssertEqual(session.count,0)
        XCTAssertTrue(try p.page.render(p.assets).bytes == before.bytes)
        p.page.stroke(from:(pad.x+32,pad.y+16),to:(pad.x+32,pad.y+16),color:1,size:1)
        XCTAssertNil(hit(32))
        p.page.showInk = false
        p.page.layers[0].visible = false
        XCTAssertNil(hit(32))
    }

    func testLinksAndArchive() throws {
        var p = StudioProject()
        let first = p.active
        p.newPage()
        var button = PanelControl(.button)
        button.target = first
        p.page.layers = [PageLayer(control:button)]
        let bytes = try p.encoded()
        var saved = try StudioProject(data:bytes)
        let hit = try XCTUnwrap(saved.page.controlHit(x:120,y:120,assets:saved.assets))
        var session = ControlSession()
        session.pressed = hit
        XCTAssertEqual(session.release(hit,on:saved.page),first)
        saved.selectPage(first)
        saved.deletePage()
        XCTAssertNil(saved.page.layers[0].control?.target)
        XCTAssertNoThrow(try saved.encoded())
        saved.page.layers[0].control?.target = first
        XCTAssertThrowsError(try saved.encoded())
        var plist = try XCTUnwrap(PropertyListSerialization.propertyList(from:bytes,format:nil) as? [String:Any])
        XCTAssertEqual(plist["version"] as? Int,9)
        plist["version"] = 8
        XCTAssertThrowsError(try StudioProject(data:PropertyListSerialization.data(fromPropertyList:plist,format:.binary,options:0)))
    }

    func testPreviewProgressAndPINAreTemporary() throws {
        var p = StudioProject()
        p.page.layers = [PageLayer(control:PanelControl(.keypad))]
        var session = ControlSession()
        let hit = try XCTUnwrap(p.page.controlHit(x:56,y:66,assets:p.assets))
        session.pressed = hit
        _ = session.release(hit,on:p.page)
        session.progress = 100
        for kind in [ControlKind.pin,.progress] {
            p.page.layers = [PageLayer(control:PanelControl(kind))]
            let original = try Pack.build(p.pageAssets()).0
            let preview = try p.page.preview(p.assets,values:nil,session:session)
            XCTAssertFalse(try p.page.render(p.assets).bytes == preview.image.bytes)
            XCTAssertTrue(try Pack.build(p.pageAssets()).0 == original)
        }
        p.page.layers[0].control?.percent = 101
        XCTAssertThrowsError(try p.encoded())
    }
}
