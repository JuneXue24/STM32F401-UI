import Foundation

/// Only edges reachable by a physical key are traversed. PIN confirmation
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

    public let id: UInt32
    public let title: String
    public let edges: [Edge]
    public let fromHome: [Edge]?
    public let toHome: [Edge]?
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
        let outward = shortest(from:home)
        return sheets.map { sheet in
            BoardFlow(id:sheet.id,title:sheet.title,edges:edges[sheet.id] ?? [],
                      fromHome:outward[sheet.id],toHome:shortest(from:sheet.id)[home])
        }
    }
}
