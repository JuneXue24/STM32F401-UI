import XCTest
@testable import UIResourceCore

final class StudioThemeTests: XCTestCase {
    private func demo() throws -> StudioProject {
        let root = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try StudioProject(data:Data(contentsOf:root.appendingPathComponent("Examples/SmartHome.uifstudio")))
    }

    func testPresetsPreserveFlowAndRoundTrip() throws {
        let original = try demo()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let flow = try encoder.encode(original.boardFlow)
        for theme in StudioTheme.allCases {
            let p = original.themed(ThemeOptions(theme),allPages:true)
            let saved = try StudioProject(data:p.encoded())
            XCTAssertEqual(saved.active,original.active)
            XCTAssertEqual(saved.homeDelay,original.homeDelay)
            XCTAssertEqual(try encoder.encode(saved.boardFlow),flow)
            for (a,b) in zip(p.sheets,saved.sheets) {
                XCTAssertEqual(b.content.background,theme.background)
                XCTAssertTrue(try a.content.render(p.assets).bytes == b.content.render(saved.assets).bytes)
                for f in b.content.fields where f.enabled { XCTAssertEqual(f.color,theme.foreground) }
            }
        }
    }

    func testCurrentOnlyAndLayerProtection() throws {
        var p = StudioProject()
        p.page.layers = (0..<3).map { _ in PageLayer(control:PanelControl(.button)) }
        p.page.layers[1].locked = true
        p.page.layers[2].visible = false
        p.page.stroke(from:(1,1),to:(10,10),color:4,size:3)
        p.newPage(copy:true)
        let updated = p.themed(ThemeOptions(.amber),allPages:false)
        XCTAssertEqual(updated.page.layers.map { $0.control?.accent },[7,9,9])
        XCTAssertEqual(updated.page.ink,p.page.ink)
        XCTAssertEqual(updated.sheets[0].content.layers.first?.control?.accent,9)
        XCTAssertEqual(p.page.layers.first?.control?.accent,9)
    }

    func testFormatAndDowngrade() throws {
        let p = try demo()
        let styled = p.themed(ThemeOptions(.lagoon),allPages:true)
        func plist(_ project: StudioProject) throws -> [String:Any] {
            try XCTUnwrap(PropertyListSerialization.propertyList(from:project.encoded(),format:nil) as? [String:Any])
        }
        var record = try plist(styled)
        XCTAssertEqual(record["version"] as? Int,13)
        record["version"] = 12
        let invalid = try PropertyListSerialization.data(fromPropertyList:record,format:.binary,options:0)
        XCTAssertThrowsError(try StudioProject(data:invalid))
        XCTAssertEqual(try plist(styled.themed(ThemeOptions(.mint),allPages:true))["version"] as? Int,12)
    }

    func testShapeFlagsAndStatus() throws {
        let p = try demo()
        var options = ThemeOptions(.amber)
        let first = p.themed(options,allPages:true)
        XCTAssertEqual(first.sheets[4].content.layers[0].shape?.fill,5)
        XCTAssertEqual(first.sheets[5].content.layers[0].shape?.fill,4)
        options.preserveStatus = false
        XCTAssertEqual(p.themed(options,allPages:true).sheets[4].content.layers[0].shape?.fill,7)
        options.includeShapes = false
        options.tintIcons = false
        let second = p.themed(options,allPages:true)
        XCTAssertEqual(second.sheets[2].content.layers[0].shape?.fill,9)
        XCTAssertEqual(second.page.layers.first?.tint,p.page.layers.first?.tint)
    }

    func testProfilesAndDisplaySizes() throws {
        var p = StudioProject()
        p.page.layers = [PageLayer(control:PanelControl(.button))]
        for size in Display.allCases {
            p.resizePages(to:size)
            var options = ThemeOptions(.glacier)
            let rounded = try p.themed(options,allPages:true).page.render(p.assets)
            options.profile = .square
            let square = try p.themed(options,allPages:true).page.render(p.assets)
            options.profile = .capsule
            let capsule = try p.themed(options,allPages:true).page.render(p.assets)
            XCTAssertFalse(rounded.bytes == square.bytes)
            XCTAssertFalse(capsule.bytes == rounded.bytes)
        }
    }
}
