import XCTest
@testable import UIResourceCore

final class RGBThemeTests: XCTestCase {
    private let colors = RGBTheme(background:0x1082,foreground:0xFFE0,accent:0xA37F)
    private var options: ThemeOptions {
        var value = ThemeOptions(.lagoon)
        value.custom = colors
        return value
    }

    func testEveryColorAndContrast() {
        for word in UInt16.min...UInt16.max {
            guard RGBA(rgb565:word).rgb565 == word else { return XCTFail("RGB565 \(word)") }
        }
        XCTAssertEqual(RGBA.black.contrast(with:.white),21,accuracy:0.0001)
        XCTAssertEqual(RGBA.white.contrast(with:.white),1)
        XCTAssertEqual(RGBA.white.readableInk,.black)
        XCTAssertEqual(RGBA.black.readableInk,.white)
    }

    func testThemeFileValidation() throws {
        let data = try options.themeData()
        XCTAssertEqual(try ThemeOptions(themeData:data).themeData(),data)
        var file = try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any])
        file["version"] = 2
        XCTAssertThrowsError(try ThemeOptions(themeData:JSONSerialization.data(withJSONObject:file)))
        let invalid = String(decoding:data,as:UTF8.self).replacingOccurrences(of:"65504",with:"65536")
        XCTAssertThrowsError(try ThemeOptions(themeData:Data(invalid.utf8)))
        XCTAssertThrowsError(try ThemeOptions(themeData:data + Data(repeating:32,count:16384)))
    }

    func testScopeAndResize() throws {
        var p = StudioProject()
        p.page.layers = (0..<3).map { _ in PageLayer(control:PanelControl(.button)) }
        p.page.layers[1].locked = true
        p.page.layers[2].visible = false
        p.page.stroke(from:(1,1),to:(5,5),color:9,size:1)
        p.newPage(copy:true)
        var styled = p.themed(options,allPages:false)
        XCTAssertNil(styled.sheets[0].content.themeOptions)
        XCTAssertEqual(styled.page.layers.map { $0.customColors },[colors,nil,nil])
        XCTAssertEqual(styled.page.ink,p.page.ink)
        for display in Display.allCases {
            styled.resizePages(to:display)
            XCTAssertEqual(styled.page.themeOptions?.custom,colors)
        }
    }

    func testArchiveAndRuntime() throws {
        let root = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let p = try StudioProject(data:Data(contentsOf:root.appendingPathComponent("Examples/SmartHome.uifstudio")))
        let themed = p.themed(options,allPages:true)
        let data = try themed.encoded()
        var record = try XCTUnwrap(PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any])
        XCTAssertEqual(record["version"] as? Int,14)
        record["version"] = 13
        XCTAssertThrowsError(try StudioProject(data:PropertyListSerialization.data(fromPropertyList:record,format:.binary,options:0)))
        let saved = try StudioProject(data:data)
        XCTAssertEqual(try saved.page.render(saved.assets).pixel(0,0).rgb565,colors.background)
        for (a,b) in zip(themed.sheets,saved.sheets) {
            XCTAssertEqual(b.content.themeOptions?.custom,colors)
            XCTAssertTrue(try a.content.render(themed.assets).bytes == b.content.render(saved.assets).bytes)
        }
        let pages = String(decoding:try saved.pageCode(header:false),as:UTF8.self)
        XCTAssertGreaterThanOrEqual(pages.uppercased().components(separatedBy:"0XFFE0").count,3)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:folder) }
        try saved.writeActions(to:folder)
        let actions = try String(contentsOf:folder.appendingPathComponent("ui_actions.c"),encoding:.utf8)
        XCTAssertTrue(actions.contains(",\(colors.accent)u}"))
    }
}
