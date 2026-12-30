import XCTest
@testable import UIResourceCore

final class ComponentTests: XCTestCase {
    func testTransparentCropOnEveryDisplay() throws {
        for display in UIResourceCore.Display.allCases {
            var page = StudioPage(display: display)
            page.fields[0].enabled = true
            XCTAssertNil(try page.componentImage([]))
            let x = display.width - 1, y = display.height - 1
            for point in [(x-2,y-1), (x,y)] {
                page.stroke(from: point, to: point, color: 5, size: 1)
            }
            let image = try XCTUnwrap(page.componentImage([]))
            XCTAssertEqual(image.width, 3)
            XCTAssertEqual(image.height, 2)
            XCTAssertEqual(image.pixel(1,0), .clear)
            XCTAssertEqual(image.pixel(2,1), .red)
            page.showInk = false
            XCTAssertNil(try page.componentImage([]))
        }
    }

    func testLayerClipTintAndHidden() throws {
        var page = StudioPage()
        let asset = Asset(id: 1, name: "A", category: "test", kind: .icon,
                          raster: Raster(5, 5, background: .white))
        var layer = PageLayer(asset)
        layer.visible = false
        page.layers = [layer]
        layer.id = UUID()
        layer.visible = true
        layer.tint = 4
        layer.move(toX: -3, y: -2)
        page.layers.append(layer)
        let image = try XCTUnwrap(page.componentImage([asset]))
        XCTAssertEqual(image.width, 2)
        XCTAssertEqual(image.height, 3)
        XCTAssertEqual(image.pixel(0,0), .green)
    }

    func testReuseAndRoundTrip() throws {
        var project = StudioProject()
        let button = try XCTUnwrap(project.components.first { $0.name == "button" })
        try project.insertComponent(button.id)
        let id = try project.saveComponent(named: " 确认 ")
        XCTAssertEqual(project.page.layers.count, 1)
        project.newPage()
        let first = try project.insertComponent(id)
        let second = try project.insertComponent(id)
        XCTAssertNotEqual(first, second)
        let restored = try StudioProject(data: project.encoded())
        XCTAssertEqual(restored.page.layers.map(\.source), [id, id])
        XCTAssertEqual(restored.components.first { $0.id == id }?.name, "确认")
        XCTAssertEqual(try restored.page.render(restored.assets).bytes,
                       try project.page.render(project.assets).bytes)
    }

    func testInvalidOperationsDoNotChangeProject() throws {
        var project = StudioProject()
        XCTAssertThrowsError(try project.saveComponent(named: "空"))
        let asset = try XCTUnwrap(project.components.first)
        for _ in 0..<64 { try project.insertComponent(asset.id) }
        XCTAssertThrowsError(try project.insertComponent(asset.id))
        for name in ["  ", " BUTTON ", String(repeating: "a", count: 49)] {
            XCTAssertThrowsError(try project.saveComponent(named: name))
        }
        XCTAssertEqual(project.page.layers.count, 64)
        XCTAssertEqual(project.components.count, Catalog.components.count)
    }
}
