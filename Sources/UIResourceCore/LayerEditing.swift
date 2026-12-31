import Foundation

public extension PageLayer {
    var isLocked: Bool { locked == true }
    var editable: Bool { visible && !isLocked }
}

public extension StudioPage {
    var editableIDs: Set<UUID> { Set(layers.filter(\.editable).map(\.id)) }

    func members(of id: UUID) -> Set<UUID> {
        guard let layer = layers.first(where: { $0.id == id }) else { return [] }
        guard let group = layer.groupID else { return [id] }
        return Set(layers.filter { $0.groupID == group }.map(\.id))
    }

    func expanded(_ ids: Set<UUID>) -> Set<UUID> {
        let groups = Set(layers.filter { ids.contains($0.id) }.compactMap(\.groupID))
        return Set(layers.filter { layer in
            layer.editable && (ids.contains(layer.id) || layer.groupID.map(groups.contains) == true)
        }.map(\.id))
    }

    mutating func setLocked(_ value: Bool, for id: UUID) {
        let ids = members(of: id)
        for i in layers.indices where ids.contains(layers[i].id) {
            layers[i].locked = value ? true : nil
        }
    }

    mutating func setVisible(_ value: Bool, for id: UUID) {
        let ids = members(of: id)
        for i in layers.indices where ids.contains(layers[i].id) && !layers[i].isLocked {
            layers[i].visible = value
        }
    }

    mutating func group(_ ids: Set<UUID>, together: Bool) {
        let all = expanded(ids)
        guard all.count >= 2 else { return }
        let group = together ? UUID() : nil
        for i in layers.indices where all.contains(layers[i].id) { layers[i].groupID = group }
    }

    mutating func deleteLayers(_ ids: Set<UUID>) {
        let all = expanded(ids)
        layers.removeAll { all.contains($0.id) }
    }

    @discardableResult
    mutating func duplicateLayers(_ ids: Set<UUID>) -> Set<UUID> {
        let all = expanded(ids)
        guard !all.isEmpty, layers.count + all.count <= 64 else { return [] }
        let shifted = arranged(all, .move(4, 4, snap: false)) ?? self
        var groups = [UUID: UUID]()
        var copies = [PageLayer]()
        for var layer in shifted.layers where all.contains(layer.id) {
            layer.id = UUID()
            if let old = layer.groupID {
                let fresh = groups[old] ?? UUID()
                groups[old] = fresh
                layer.groupID = fresh
            }
            copies.append(layer)
        }
        layers += copies
        return Set(copies.map(\.id))
    }

    /// Use the original target index. Locked layers are fixed barriers.
    @discardableResult
    mutating func reorderLayer(_ source: UUID, onto target: UUID) -> Bool {
        guard source != target,
              let a = layers.firstIndex(where: { $0.id == source && $0.editable && $0.groupID == nil }),
              let b = layers.firstIndex(where: { $0.id == target }),
              !layers[min(a,b)...max(a,b)].contains(where: { $0.isLocked || $0.groupID != nil })
        else { return false }
        let item = layers.remove(at: a)
        layers.insert(item, at: b)
        return true
    }

    func validateEditing() throws {
        var groups = [UUID: [PageLayer]]()
        for layer in layers {
            if let name = layer.label, name.count > 48 { throw ProjectError.invalid }
            if let id = layer.groupID { groups[id, default: []].append(layer) }
        }
        for group in groups.values {
            guard group.count >= 2, let first = group.first,
                  group.allSatisfy({ $0.isLocked == first.isLocked && $0.visible == first.visible })
            else { throw ProjectError.invalid }
        }
    }
}
