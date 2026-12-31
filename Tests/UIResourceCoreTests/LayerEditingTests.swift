import Foundation
import XCTest
@testable import UIResourceCore

final class LayerEditingTests: XCTestCase {
    func sample() throws -> StudioProject {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Examples/GroupLayout.uifstudio")
        return try StudioProject(data: Data(contentsOf: url))
    }

    func testLegacyRoundTripAndUnchangedPixels() throws {
        var p = try sample()
        let initial = try p.page.render(p.assets)
        let ids = p.page.visibleIDs
        let first = p.page.layers[0].id
        XCTAssertEqual(ids, p.page.editableIDs)
        p.page.group(ids, together: true)
        p.page.layers[0].label = "门锁"
        p.page.setLocked(true, for: first)
        let reopened = try StudioProject(data: p.encoded())
        XCTAssertEqual(reopened.page.members(of: first), ids)
        XCTAssertEqual(reopened.page.layers.first?.label, "门锁")
        XCTAssertTrue(reopened.page.editableIDs.isEmpty)
        XCTAssertEqual(try reopened.page.render(reopened.assets).bytes, initial.bytes)
    }

    func testLockAndVisibility() throws {
        var page = try sample().page
        let ids = page.visibleIDs
        let id = page.layers[0].id
        page.group(ids, together:true)
        page.setLocked(true, for:id)
        XCTAssertNil(page.arranged(ids,.move(1,0,snap:false)))
        XCTAssertTrue(page.duplicateLayers(ids).isEmpty)
        page.deleteLayers(ids)
        page.setVisible(false,for:id)
        XCTAssertEqual(page.visibleIDs,ids)
        XCTAssertTrue(page.layersInBox(x1:0,y1:0,x2:320,y2:240).isEmpty)
        page.setLocked(false,for:id)
        page.setVisible(false,for:id)
        XCTAssertTrue(page.visibleIDs.isEmpty)
        page.setVisible(true,for:id)
        page.group([id],together:false)
        XCTAssertTrue(page.layers.allSatisfy { $0.groupID == nil })
    }

    func testDuplicateGroupsAreIndependent() throws {
        var page = try sample().page
        let first = page.layers[0].id
        let ids = page.visibleIDs
        page.group(ids,together:true)
        XCTAssertEqual(page.layersInBox(x1:12,y1:45,x2:13,y2:46),ids)
        let copies = page.duplicateLayers([first])
        XCTAssertEqual(copies.count,3)
        XCTAssertTrue(copies.isDisjoint(with:ids))
        XCTAssertEqual(page.members(of:first),ids)
        XCTAssertEqual(page.members(of:page.layers[3].id),copies)
        XCTAssertEqual(page.layers.map(\.x),[12,75,276,16,79,280])
        XCTAssertNil(page.arranged(ids,.align(.left)))
        page.deleteLayers([first])
        XCTAssertEqual(page.visibleIDs,copies)
    }

    func testCapacityIsAtomic() throws {
        var page = try sample().page
        let original = page.visibleIDs
        while page.layers.count < 62 { _ = page.duplicateLayers([page.layers[0].id]) }
        let before = page.layers.map(\.id)
        XCTAssertTrue(page.duplicateLayers(original).isEmpty)
        XCTAssertEqual(page.layers.map(\.id),before)
        XCTAssertEqual(page.duplicateLayers(Set(before.prefix(2))).count,2)
        XCTAssertEqual(page.layers.count,64)
    }

    func testSingleAndGroupedNudges() throws {
        var page = try sample().page
        let id = page.layers[0].id
        page = try XCTUnwrap(page.arranged([id],.move(1,0,snap:false)))
        XCTAssertEqual(page.layers.map(\.x),[13,75,276])
        page.group(page.visibleIDs,together:true)
        page = try XCTUnwrap(page.arranged([id],.move(-10,0,snap:false)))
        XCTAssertEqual(page.layers.map(\.x),[3,65,266])
    }

    func testReorderHonorsLocksAndGroups() throws {
        var page = try sample().page
        let ids = page.layers.map(\.id)
        page.setLocked(true, for: ids[1])
        XCTAssertFalse(page.reorderLayer(ids[2], onto: ids[0]))
        page.setLocked(false, for: ids[1])
        XCTAssertTrue(page.reorderLayer(ids[2], onto: ids[0]))
        XCTAssertEqual(page.layers.map(\.id), [ids[2], ids[0], ids[1]])
        page.group([ids[0],ids[1]], together:true)
        XCTAssertFalse(page.reorderLayer(ids[2], onto: ids[1]))
    }

    func testRejectMalformedGroupAndLabel() throws {
        var p = try sample()
        p.page.layers[0].groupID = UUID()
        XCTAssertThrowsError(try p.encoded())
        p.page.layers[0].groupID = nil
        p.page.layers[0].label = String(repeating:"字",count:49)
        XCTAssertThrowsError(try p.encoded())
    }
}
