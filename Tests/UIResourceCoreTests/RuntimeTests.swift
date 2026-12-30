import XCTest
@testable import UIResourceCore
final class RuntimeTests: XCTestCase {
    func testSettingsSurvive() throws {
        var p = StudioProject()
        p.page.fields[0].enabled = true
        p.page.fields[0].x = 42
        p.newPage(copy:true)
        p.page.fields[0].enabled = false
        let q = try StudioProject(data:p.encoded())
        XCTAssertEqual(q.sheets[0].content.fields[0].x,42)
        XCTAssertTrue(q.sheets[0].content.fields[0].enabled)
        XCTAssertFalse(q.page.fields[0].enabled)
        let code = String(decoding:try q.pageCode(header:false),as:UTF8.self)
        XCTAssertTrue(code.contains("{42,10,60,14,0xFFFF}"))
        p.page.fields[0].width = Int.max
        XCTAssertThrowsError(try p.encoded())
    }
    func testKit() throws {
        let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:target) }
        let p = StudioProject()
        let m = try p.exportRuntime(to:target)
        XCTAssertEqual(m.entries.count,448)
        try Pack.verify(Data(contentsOf:target.appendingPathComponent("ui_assets.bin")))
        for file in ["ui_runtime.h","ui_pack.c","ui_pages.h","ui_pages.c","ui_task.example.h"] {
            XCTAssertTrue(FileManager.default.fileExists(atPath:target.appendingPathComponent(file).path))
        }
        XCTAssertThrowsError(try p.exportRuntime(to:target))
    }
}
