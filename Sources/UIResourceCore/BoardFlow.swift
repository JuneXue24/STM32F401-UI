import Foundation

/// Keep key-only paths separate from conditional event routes. PIN confirmation
/// represents a successful business callback, never a stored PIN.
public struct BoardFlow: Encodable, Identifiable {
    public struct Edge: Encodable, Identifiable {
        public var id: Int { binding.action }
        public let binding: ActionBinding
        public let key: String?
        public let mask: UInt16?
        public var trigger: String { key == "keypad" ? "六位验证 + #" : key ?? "未分配" }
        public var connected: Bool { key != nil && binding.target != nil }
    }

    public struct EventPath: Encodable {
        public let symbol: String
        public let title: String
        public let destination: UInt32
        public let keys: [Edge]
    }

    public let id: UInt32
    public let title: String
    public let edges: [Edge]
    public let fromHome: [Edge]?
    public let toHome: [Edge]?
    public let incomingEvents: [EventPath]
    public let viaEvent: EventPath?
    public let returnViaEvent: EventPath?
    public let automaticReturnSeconds: Int?
    public var requiresEvent: Bool { fromHome == nil && viaEvent != nil }
    public var unreachable: Bool { fromHome == nil && viaEvent == nil }
    // An external notification may never arrive. Do not count it as a guaranteed exit.
    public var needsExit: Bool { toHome == nil && automaticReturnSeconds == nil }
    public var combinedIssueCount: Int {
        edges.filter { !$0.connected }.count + (unreachable ? 1 : 0) + (needsExit ? 1 : 0)
    }
    public var issueCount: Int {
        edges.filter { !$0.connected }.count + (fromHome == nil ? 1 : 0) + (toHome == nil ? 1 : 0)
    }
}

public extension StudioProject {
    var boardFlow: [BoardFlow] {
        guard display == .smartLock, let home = sheets.first?.id else { return [] }
        // CY8CMBR3116 BUTTON_STA, bit 0 through bit 11.
        let pads = Array("7*41250836#9").map(String.init)
        let edges = Dictionary(grouping:smartLockKeys.map { entry in
            BoardFlow.Edge(binding:entry.binding,key:entry.key,
                           mask:pads.firstIndex(of:entry.key ?? "").map { UInt16(1) << $0 })
        }, by:{ $0.binding.page })

        func shortest(from start: UInt32) -> [UInt32:[BoardFlow.Edge]] {
            var paths: [UInt32:[BoardFlow.Edge]] = [start:[]]
            var queue = [start]
            var index = 0
            while index < queue.count {
                let page = queue[index]
                index += 1
                for edge in edges[page] ?? [] where edge.connected {
                    guard let target = edge.binding.target, paths[target] == nil else { continue }
                    paths[target] = (paths[page] ?? []) + [edge]
                    queue.append(target)
                }
            }
            return paths
        }
        // Events are global. Only the last event and the keys after it matter.
        // A multi-source BFS selects the fewest subsequent keys, then stable event order.
        var incoming = [UInt32:[BoardFlow.EventPath]]()
        var paths = [UInt32:BoardFlow.EventPath]()
        var queue = [UInt32]()
        for event in BoardEvent.allCases {
            guard let id = eventTarget(event) else { continue }
            let entry = BoardFlow.EventPath(symbol:event.symbol,title:event.title,destination:id,keys:[])
            incoming[id,default:[]].append(entry)
            if paths[id] == nil {
                paths[id] = entry
                queue.append(id)
            }
        }
        var index = 0
        while index < queue.count {
            let page = queue[index]
            index += 1
            guard let root = paths[page] else { continue }
            for edge in edges[page] ?? [] where edge.connected {
                guard let target = edge.binding.target, paths[target] == nil else { continue }
                paths[target] = BoardFlow.EventPath(symbol:root.symbol,title:root.title,
                                                   destination:root.destination,keys:root.keys + [edge])
                queue.append(target)
            }
        }
        let outward = shortest(from:home)
        return sheets.map { sheet in
            let back = shortest(from:sheet.id)[home]
            return BoardFlow(id:sheet.id,title:sheet.title,edges:edges[sheet.id] ?? [],
                             fromHome:outward[sheet.id],toHome:back,
                             incomingEvents:incoming[sheet.id] ?? [],
                             viaEvent:outward[sheet.id] == nil ? paths[sheet.id] : nil,
                             returnViaEvent:back == nil ? paths[home] : nil,
                             automaticReturnSeconds:sheet.id != home && homeDelay > 0 ? homeDelay : nil)
        }
    }
}
