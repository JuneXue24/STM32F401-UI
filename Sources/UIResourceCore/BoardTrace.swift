import Foundation

public enum BoardFault: String, CaseIterable {
    case touch = "触摸读取失败"
    case multiple = "多键冲突"
    case timeout = "输入超时"
}

/// Session-only trace. Keep the resulting UI state, never raw keypad input.
public struct BoardTrace {
    public struct Frame: Identifiable {
        public let id: Int
        public let elapsed: TimeInterval
        public let title: String
        public let source, destination: UInt32
        public let warning: Bool
        public let session: ControlSession
        public let values: PreviewValues

        public func image(in project: StudioProject) throws -> Raster {
            guard let page = project.sheets.first(where:{ $0.id == destination }) else { throw ProjectError.invalid }
            return try page.content.preview(project.assets,values:project.previewValues(values),session:session).image
        }
    }

    public static let limit = 200
    public private(set) var frames = [Frame]()
    private var nextID = 1
    private var started: TimeInterval?

    public init() {}

    public mutating func clear() { self = BoardTrace() }

    private mutating func append(_ title: String, from source: UInt32, project: StudioProject,
                                 session: ControlSession, values: PreviewValues, warning: Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        if started == nil { started = now }
        var snapshot = session
        snapshot.pressed = nil
        let frame = Frame(id:nextID,elapsed:now-(started ?? now),title:title,
                          source:source,destination:project.active,warning:warning,session:snapshot,values:values)
        if frames.count == Self.limit { frames.removeFirst() }
        frames.append(frame)
        nextID += 1
    }

    public mutating func visit(_ id: UInt32, automatic: Bool = false, project: inout StudioProject,
                               session: inout ControlSession, values: PreviewValues) {
        guard project.sheets.contains(where:{ $0.id == id }) else { return }
        let source = project.active
        project.selectPage(id)
        session = ControlSession()
        append(automatic ? "空闲返回" : "进入页面",from:source,project:project,session:session,values:values)
    }

    public mutating func press(_ key: String, approved: Bool, project: inout StudioProject,
                               session: inout ControlSession, values: PreviewValues) {
        guard SmartLockKey.buttons.contains(key) else { return }
        let source = project.active
        let keys = project.smartLockKeys.filter { $0.binding.page == source }
        let item = keys.first { $0.key == key || $0.key == "keypad" }
        let prior = session.count
        let target = session.boardPress(key,page:source,mapping:keys,approved:approved)
        if let target { project.selectPage(target) }
        let title: String
        let warning: Bool
        if item?.key == "keypad" {
            if key == "#" {
                title = target != nil ? "验证通过" : (prior < 6 ? "位数不足" : (item?.binding.target == nil ? "未连接目标" : "验证拒绝"))
                warning = target == nil
            } else if key == "*" {
                title = "删除一位"
                warning = false
            } else {
                title = prior == 6 ? "输入已满" : "输入一位"
                warning = prior == 6
            }
        } else {
            title = item == nil ? "未分配按键" : "按键 " + key
            warning = target == nil
        }
        append(title,from:source,project:project,session:session,values:values,warning:warning)
    }

    @discardableResult
    public mutating func event(_ event: BoardEvent, project: inout StudioProject,
                               session: inout ControlSession, values: PreviewValues) -> Bool {
        let source = project.active
        let applied = project.simulateEvent(event,session:&session)
        append(event.title,from:source,project:project,session:session,values:values,warning:!applied)
        return applied
    }

    public mutating func fault(_ fault: BoardFault, project: StudioProject,
                               session: inout ControlSession, values: PreviewValues) {
        session = ControlSession()
        append(fault.rawValue,from:project.active,project:project,session:session,values:values,warning:true)
    }
}
