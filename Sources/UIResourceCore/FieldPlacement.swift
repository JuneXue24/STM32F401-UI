public struct FieldDrag: Equatable {
    public let index: Int
    public let resizing: Bool
    public init(index: Int, resizing: Bool = false) {
        self.index = index
        self.resizing = resizing
    }
}

public extension StudioPage {
    /// Coordinates are relative to the scaled artboard, not the scroll view.
    func fieldHit(x: Double, y: Double, zoom: Double, selected: Int) -> FieldDrag? {
        guard zoom.isFinite, zoom > 0 else { return nil }
        let boxes = fields
        for i in [selected] + boxes.indices.reversed().filter({ $0 != selected }) where boxes.indices.contains(i) {
            let field = boxes[i]
            let right = Double(field.x + field.width)*zoom
            let bottom = Double(field.y + field.height)*zoom
            let w = Double(field.width)*zoom, h = Double(field.height)*zoom
            guard field.enabled, x >= Double(field.x)*zoom, y >= Double(field.y)*zoom,
                  x < right, y < bottom else { continue }
            let grip = min(12,w/2,h/2)
            return FieldDrag(index:i,resizing:i == selected && x >= right-grip && y >= bottom-grip)
        }
        return nil
    }

    /// Apply the total translation to the original page on every drag event.
    func placingField(_ drag: FieldDrag, dx: Int, dy: Int, snap: Bool = false,
                      guides: CanvasGuides = CanvasGuides()) -> StudioPage? {
        let boxes = fields
        guard boxes.indices.contains(drag.index), boxes[drag.index].enabled else { return nil }
        var box = boxes[drag.index]
        let x = max(-display.width,min(display.width,dx))
        let y = max(-display.height,min(display.height,dy))
        if drag.resizing {
            box.width = max(1,min(display.width-box.x,box.width+x))
            box.height = max(1,min(display.height-box.y,box.height+y))
        } else {
            let peers = boxes.indices.filter { $0 != drag.index && boxes[$0].enabled }.map { boxes[$0] }
            func move(_ p: Int, _ delta: Int, _ size: Int, _ extent: Int,
                      _ others: [(Int,Int)], _ lines: Set<Int>) -> Int {
                guard delta != 0 else { return p }
                let raw = p + delta
                let target = snap ? snappedOrigin(raw,size,extent,others,lines,tolerance:3) : raw
                return max(0,min(extent-size,target))
            }
            box.x = move(box.x,x,box.width,display.width,peers.map { ($0.x,$0.width) },guides.x)
            box.y = move(box.y,y,box.height,display.height,peers.map { ($0.y,$0.height) },guides.y)
        }
        let old = boxes[drag.index]
        guard box.x != old.x || box.y != old.y || box.width != old.width || box.height != old.height else { return nil }
        var result = self
        result.fields[drag.index] = box
        return result
    }
}
