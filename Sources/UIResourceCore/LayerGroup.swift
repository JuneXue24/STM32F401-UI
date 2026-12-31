import Foundation

public enum GroupLayout {
    case move(Int, Int, snap: Bool)
    case align(LayerPlacement)
    case distribute(horizontal: Bool)
}

public extension StudioPage {
    var visibleIDs: Set<UUID> { Set(layers.filter(\.visible).map(\.id)) }

    /// A marquee intersects layer frames, including their transparent margins.
    func layersInBox(x1: Double, y1: Double, x2: Double, y2: Double) -> Set<UUID> {
        let left = max(0, min(x1, x2)), right = min(Double(display.width), max(x1, x2))
        let top = max(0, min(y1, y2)), bottom = min(Double(display.height), max(y1, y2))
        guard right > left, bottom > top else { return [] }
        return expanded(Set(layers.filter { layer in
            layer.visible && Double(layer.x) < right && Double(layer.x + layer.width) > left &&
                Double(layer.y) < bottom && Double(layer.y + layer.height) > top
        }.map(\.id)))
    }

    /// Return nil when the layout would hide a layer or require negative spacing.
    func arranged(_ ids: Set<UUID>, _ layout: GroupLayout, guides: CanvasGuides = CanvasGuides()) -> StudioPage? {
        let members = expanded(ids)
        let indices = layers.indices.filter { members.contains(layers[$0].id) }
        if case .move = layout {
            guard !indices.isEmpty else { return nil }
        } else {
            guard indices.count >= 2, indices.allSatisfy({ layers[$0].groupID == nil }) else { return nil }
        }
        let group = indices.map { layers[$0] }
        guard var bounds = group.first else { return nil }
        let left = group.map(\.x).min()!, top = group.map(\.y).min()!
        let right = group.map { $0.x + $0.width }.max()!
        let bottom = group.map { $0.y + $0.height }.max()!
        bounds.x = left
        bounds.y = top
        bounds.width = right - left
        bounds.height = bottom - top
        var result = self
        switch layout {
        case let .move(dx, dy, snap):
            // Intersect every member's legal offsets so the group stays rigid.
            let minX = group.map { 1 - $0.width - $0.x }.max()!
            let minY = group.map { 1 - $0.height - $0.y }.max()!
            let maxX = display.width - 1 - group.map(\.x).max()!
            let maxY = display.height - 1 - group.map(\.y).max()!
            bounds.x += min(maxX, max(minX, dx))
            bounds.y += min(maxY, max(minY, dy))
            if snap && (dx != 0 || dy != 0) {
                bounds.snap(on: display, near: layers.filter { !members.contains($0.id) }, guides: guides)
            }
            let tx = min(maxX, max(minX, bounds.x - left))
            let ty = min(maxY, max(minY, bounds.y - top))
            for i in indices {
                result.layers[i].x += tx
                result.layers[i].y += ty
            }
        case let .align(edge):
            for i in indices {
                let l = layers[i]
                switch edge {
                case .left: result.layers[i].x = left
                case .right: result.layers[i].x = right - l.width
                case .centerX: result.layers[i].x = left + (bounds.width - l.width) / 2
                case .top: result.layers[i].y = top
                case .bottom: result.layers[i].y = bottom - l.height
                case .centerY: result.layers[i].y = top + (bounds.height - l.height) / 2
                }
            }
        case let .distribute(horizontal):
            guard indices.count >= 3 else { return nil }
            let axis: WritableKeyPath<PageLayer, Int> = horizontal ? \.x : \.y
            let size: KeyPath<PageLayer, Int> = horizontal ? \.width : \.height
            let order = indices.sorted { layers[$0][keyPath: axis] < layers[$1][keyPath: axis] }
            let span = horizontal ? bounds.width : bounds.height
            let free = span - group.reduce(0) { $0 + $1[keyPath: size] }
            guard free >= 0 else { return nil }
            let gaps = order.count - 1
            var cursor = horizontal ? left : top
            for (rank, i) in order.enumerated() {
                result.layers[i][keyPath: axis] = cursor + (rank * free + gaps / 2) / gaps
                cursor += layers[i][keyPath: size]
            }
        }
        for i in indices {
            let l = result.layers[i]
            guard l.x > -l.width, l.y > -l.height, l.x < display.width, l.y < display.height else { return nil }
        }
        return result
    }
}
