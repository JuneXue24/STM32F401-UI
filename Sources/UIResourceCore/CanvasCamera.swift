import Foundation

/// View-only coordinates. The origin is relative to the viewport centre.
public struct CanvasCamera: Equatable {
    public private(set) var zoom = 1.0
    public private(set) var panX = 0.0
    public private(set) var panY = 0.0
    public init() {}

    public mutating func fit(_ panel: Display, width: Double, height: Double) {
        let ratio = min((width - 24) / Double(panel.width), (height - 24) / Double(panel.height))
        zoom = min(16, max(0.25, ratio))
        panX = 0
        panY = 0
    }

    public mutating func magnify(to proposed: Double, x: Double = 0, y: Double = 0) {
        guard proposed.isFinite, x.isFinite, y.isFinite else { return }
        let next = min(16, max(0.25, proposed))
        panX = x - (x - panX) * next / zoom
        panY = y - (y - panY) * next / zoom
        zoom = next
    }

    public mutating func pan(dx: Double, dy: Double, panel: Display, width: Double, height: Double) {
        func limit(_ value: Double, _ pixels: Int, _ space: Double) -> Double {
            let maximum = max(0, (space + Double(pixels) * zoom) / 2 - 24)
            return max(-maximum, min(maximum, value))
        }
        panX = limit(panX + dx, panel.width, width)
        panY = limit(panY + dy, panel.height, height)
    }

    public func pixel(_ location: Double, horizontal: Bool, panel: Display, extent: Double) -> Double {
        let offset = horizontal ? panX : panY
        let length = horizontal ? panel.width : panel.height
        return (location - extent / 2 - offset) / zoom + Double(length) / 2
    }

    public var tickInterval: Int {
        [2, 5, 10, 20, 40, 80, 160].first { Double($0) * zoom >= 32 } ?? 160
    }
}

public struct CanvasGuides: Equatable {
    public var x: Set<Int> = []
    public var y: Set<Int> = []
    public init() {}
    public mutating func place(_ position: Int, vertical: Bool, panel: Display) {
        if vertical {
            if (0...panel.width).contains(position) { x.insert(position) }
        } else if (0...panel.height).contains(position) { y.insert(position) }
    }
}


public struct DragMetrics {
    public let left, top, width, height, dx, dy: Int
    public let lines: CanvasGuides
    public let horizontalGap, verticalGap: Int?

    public init?(original: StudioPage, current: StudioPage, ids: Set<UUID>, guides: CanvasGuides) {
        let moved = current.layers.filter { ids.contains($0.id) }
        guard let first = moved.first, let old = original.layers.first(where: { $0.id == first.id }),
              let x = moved.map(\.x).min(), let y = moved.map(\.y).min(),
              let right = moved.map({ $0.x + $0.width }).max(),
              let bottom = moved.map({ $0.y + $0.height }).max() else { return nil }
        left = x
        top = y
        width = right - x
        height = bottom - y
        dx = first.x - old.x
        dy = first.y - old.y
        var matches = CanvasGuides()
        func matchesAxis(_ p: Int, _ n: Int, _ extent: Int, _ refs: Set<Int>, _ peers: [(Int, Int)]) -> Set<Int> {
            var hits = refs.intersection([p, p+n/2, p+n])
            if p == 0 { hits.insert(0) }
            if p+n == extent { hits.insert(extent) }
            if p == (extent-n)/2 { hits.insert(extent/2) }
            for (start,size) in peers {
                if p == start || p == start+size { hits.insert(p) }
                if p+n == start || p+n == start+size { hits.insert(p+n) }
                if p+n/2 == start+size/2 { hits.insert(p+n/2) }
            }
            return hits
        }
        let others = current.layers.filter { $0.visible && !ids.contains($0.id) }
        // Only measure neighbours that overlap on the perpendicular axis.
        horizontalGap = others.compactMap { layer -> Int? in
            guard layer.y < bottom, layer.y + layer.height > y else { return nil }
            let gap = max(layer.x - right, x - layer.x - layer.width)
            return gap >= 0 ? gap : nil
        }.min()
        verticalGap = others.compactMap { layer -> Int? in
            guard layer.x < right, layer.x + layer.width > x else { return nil }
            let gap = max(layer.y - bottom, y - layer.y - layer.height)
            return gap >= 0 ? gap : nil
        }.min()
        matches.x = matchesAxis(x,width,current.display.width,guides.x,others.map { ($0.x,$0.width) })
        matches.y = matchesAxis(y,height,current.display.height,guides.y,others.map { ($0.y,$0.height) })
        lines = matches
    }
}
