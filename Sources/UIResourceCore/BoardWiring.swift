import Foundation

/// Stable endpoints survive page and layer reordering.
public enum BoardSource: Hashable, Sendable {
    case control(page: UInt32, layer: UUID)
    case event(BoardEvent)
}

public struct BoardWire: Identifiable, Sendable {
    public let id: BoardSource
    public let title: String
    public let detail: String
    public let target: UInt32?
    public let locked: Bool
    public let assigned: Bool
}

public extension StudioProject {
    func boardWires(page: UInt32?) -> [BoardWire] {
        guard display == .smartLock else { return [] }
        guard let page else {
            return BoardEvent.allCases.map {
                BoardWire(id:.event($0),title:$0.title,detail:$0.module,target:eventTarget($0),
                          locked:false,assigned:true)
            }
        }
        guard let sheet = sheets.first(where:{ $0.id == page }) else { return [] }
        return smartLockKeys.filter { $0.binding.page == page }.map { item in
            let layer = sheet.content.layers[item.binding.slot-1]
            return BoardWire(id:.control(page:page,layer:layer.id),title:item.binding.label,
                             detail:item.key == "keypad" ? "六位确认" : item.description,
                             target:item.binding.target,locked:layer.isLocked,assigned:item.key != nil)
        }
    }

    /// Reject stale edits rather than overwriting a more recent binding.
    @discardableResult
    mutating func connect(_ wire: BoardWire, to target: UInt32?) -> Bool {
        guard display == .smartLock, !wire.locked, wire.target != target else { return false }
        switch wire.id {
        case .event(let event):
            guard eventTarget(event) == wire.target else { return false }
            return bindEvent(event,to:target)
        case let .control(page,layer):
            guard let route = pageRoutes.first(where:{ $0.source == page && $0.layer.id == layer }),
                  route.target == wire.target, route.layer.visible else { return false }
            return setRoute(route,to:target)
        }
    }
}

public struct BoardWiringHistory {
    private struct Edit {
        let source: BoardSource
        let before, after: UInt32?
    }
    private var undoStack = [Edit]()
    private var redoStack = [Edit]()
    public init() {}
    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    public mutating func apply(_ wire: BoardWire, to target: UInt32?, in project: inout StudioProject) -> Bool {
        guard project.connect(wire,to:target) else { return false }
        undoStack.append(Edit(source:wire.id,before:wire.target,after:target))
        redoStack.removeAll()
        return true
    }

    public mutating func replay(redo: Bool, in project: inout StudioProject) -> BoardSource? {
        guard let edit = redo ? redoStack.last : undoStack.last else { return nil }
        var page: UInt32?
        if case let .control(id,_) = edit.source { page = id }
        guard let wire = project.boardWires(page:page).first(where:{ $0.id == edit.source }),
              wire.target == (redo ? edit.before : edit.after),
              project.connect(wire,to:redo ? edit.after : edit.before) else { return nil }
        if redo {
            redoStack.removeLast()
            undoStack.append(edit)
        } else {
            undoStack.removeLast()
            redoStack.append(edit)
        }
        return edit.source
    }
}
