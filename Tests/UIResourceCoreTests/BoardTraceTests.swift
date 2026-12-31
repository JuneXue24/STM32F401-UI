import XCTest
@testable import UIResourceCore

final class BoardTraceTests: XCTestCase {
    private func demo() throws -> StudioProject {
        let root = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try StudioProject(data:Data(contentsOf:root.appendingPathComponent("Examples/SmartHome.uifstudio")))
    }

    func testPinTraceAndReplayWithoutChangingLivePage() throws {
        var p = try demo(), session = ControlSession(), trace = BoardTrace()
        let values = PreviewValues()
        func press(_ key: String, _ ok: Bool = false) {
            trace.press(key,approved:ok,project:&p,session:&session,values:values)
        }
        press("1")
        let pin = p.active
        for key in "584930" { press(String(key)) }
        let snapshot = try XCTUnwrap(trace.frames.last)
        let before = try p.page.preview(p.assets,values:values,session:session).image
        XCTAssertEqual(snapshot.session.count,6)
        XCTAssertEqual(trace.frames.dropFirst().map(\.title),Array(repeating:"输入一位",count:6))
        XCTAssertNil(snapshot.session.pressed)
        press("#")
        XCTAssertTrue(trace.frames.last?.warning == true)
        XCTAssertEqual(session.count,0)
        for _ in 0..<6 { press("2") }
        press("#",true)
        XCTAssertNotEqual(p.active,pin)
        let live = p.active
        XCTAssertEqual(try snapshot.image(in:p).bytes,before.bytes)
        XCTAssertEqual(p.active,live)
        XCTAssertEqual(trace.frames.last?.title,"验证通过")
    }

    func testFaultsAndUnmappedEvents() throws {
        var p = try demo(), session = ControlSession(), trace = BoardTrace()
        let values = PreviewValues()
        trace.press("1",approved:false,project:&p,session:&session,values:values)
        let pin = p.active
        for fault in BoardFault.allCases {
            trace.press("7",approved:false,project:&p,session:&session,values:values)
            XCTAssertFalse(trace.event(.voiceStarted,project:&p,session:&session,values:values))
            XCTAssertEqual(session.count,1)
            trace.fault(fault,project:p,session:&session,values:values)
            XCTAssertEqual(session.count,0)
            XCTAssertEqual(trace.frames.last?.destination,pin)
            XCTAssertEqual(trace.frames.last?.warning,true)
        }
        XCTAssertTrue(trace.event(.wifiOnline,project:&p,session:&session,values:values))
        XCTAssertEqual(trace.frames.last?.source,pin)
        XCTAssertEqual(trace.frames.last?.destination,p.eventTarget(.wifiOnline))
    }

    func testRetentionClearAndTimeout() throws {
        var p = try demo(), session = ControlSession(), trace = BoardTrace()
        var values = PreviewValues()
        let home = p.sheets[0].id
        for _ in 0...BoardTrace.limit {
            trace.visit(home,automatic:true,project:&p,session:&session,values:values)
        }
        XCTAssertEqual(trace.frames.count,200)
        XCTAssertEqual(trace.frames.first?.id,2)
        XCTAssertEqual(trace.frames.last?.title,"空闲返回")
        let frame = try XCTUnwrap(trace.frames.last)
        values.hour = 22
        XCTAssertNotEqual(frame.values.hour,values.hour)
        let live = try p.page.preview(p.assets,values:values,session:session).image
        XCTAssertNotEqual(try frame.image(in:p).bytes,live.bytes)
        trace.clear()
        XCTAssertTrue(trace.frames.isEmpty)
        trace.visit(home,project:&p,session:&session,values:values)
        XCTAssertEqual(trace.frames.first?.id,1)
        XCTAssertEqual(trace.frames.first?.elapsed,0)
    }
}
