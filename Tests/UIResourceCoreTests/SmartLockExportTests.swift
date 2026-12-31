import XCTest
@testable import UIResourceCore

final class SmartLockExportTests: XCTestCase {
    func testKeyAssignmentAndExclusiveKeypad() {
        var project = StudioProject()
        for _ in 0..<14 { project.page.layers.append(PageLayer(control:PanelControl(.button))) }
        project.page.layers[0].visible = false
        let keys = project.smartLockKeys
        XCTAssertEqual(keys.compactMap(\.key).joined(),"1234567890*#")
        XCTAssertEqual(keys.first?.binding.slot,2)
        XCTAssertNil(keys.last?.key)
        project.page.layers.append(PageLayer(control:PanelControl(.keypad)))
        project.page.layers.append(PageLayer(control:PanelControl(.keypad)))
        XCTAssertEqual(project.smartLockKeys.compactMap(\.key),["keypad"])
        XCTAssertEqual(project.smartLockKeys.first(where:{ $0.key != nil })?.binding.slot,15)
        project.resizePages(to:.portrait)
        XCTAssertTrue(project.smartLockKeys.isEmpty)
    }

    func testKitOnlyForSmartLockAndMatchingHeader() throws {
        var p = StudioProject()
        p.baseHex = "300000"
        var layer = PageLayer(control:PanelControl(.button))
        layer.label = "#error"
        p.page.layers = [layer]
        for screen in [Display.smartLock,.smallLandscape] {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at:root) }
            p.resizePages(to:screen)
            _ = try p.exportRuntime(to:root)
            let folder = root.appendingPathComponent("SmartLock")
            XCTAssertEqual(FileManager.default.fileExists(atPath:folder.path),screen == .smartLock)
            if screen == .smartLock {
                let map = try String(contentsOf:folder.appendingPathComponent("ui_smartlock_map.inc"),encoding:.utf8)
                let data = try Data(contentsOf:root.appendingPathComponent("ui_assets.bin"))
                XCTAssertTrue(map.contains(String(format:"0x%08Xu",data.r32(24))))
                XCTAssertTrue(map.contains("UI_ACTION_03000000_01,'1'"))
                XCTAssertFalse(map.contains("#error"))
                let header = try String(contentsOf:root.appendingPathComponent("ui_assets.h"),encoding:.utf8)
                XCTAssertTrue(header.contains("0x300000u"))
            }
        }
    }
}
