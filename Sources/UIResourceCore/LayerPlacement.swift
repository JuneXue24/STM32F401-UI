public enum LayerPlacement: String, CaseIterable {
    case left = "左对齐", centerX = "水平居中", right = "右对齐"
    case top = "顶端对齐", centerY = "垂直居中", bottom = "底端对齐"
}

public extension PageLayer {
    mutating func align(_ edge: LayerPlacement, on screen: Display) {
        switch edge {
        case .left: x = 0
        case .centerX: x = (screen.width-width)/2
        case .right: x = screen.width-width
        case .top: y = 0
        case .centerY: y = (screen.height-height)/2
        case .bottom: y = screen.height-height
        }
    }

    mutating func snap(on screen: Display, near layers: [PageLayer], tolerance: Int = 3, guides: CanvasGuides = CanvasGuides()) {
        let others = layers.filter { $0.visible && $0.id != id }
        func nearest(_ p:Int, _ length:Int, _ extent:Int, _ peers:[(Int,Int)], _ lines: Set<Int>) -> Int {
            var result = p
            var best = max(0,tolerance)
            func consider(_ candidate:Int) {
                guard candidate > -length && candidate < extent else { return }
                let delta = abs(candidate-p)
                if delta <= best {
                    result = candidate
                    best = delta-1
                }
            }
            for line in lines.sorted() {
                consider(line)
                consider(line - length / 2)
                consider(line - length)
            }
            consider(0)
            consider((extent-length)/2)
            consider(extent-length)
            for (a,n) in peers {
                consider(a)
                consider(a+n-length)
                consider(a+n/2-length/2)
                consider(a-length)
                consider(a+n)
            }
            return result
        }
        x = nearest(x,width,screen.width,others.map { ($0.x,$0.width) },guides.x)
        y = nearest(y,height,screen.height,others.map { ($0.y,$0.height) },guides.y)
    }
}
