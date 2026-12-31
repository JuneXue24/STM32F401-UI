import Foundation

public enum ShapeKind: String, Codable, CaseIterable, Sendable {
    case rectangle = "矩形", rounded = "圆角矩形", ellipse = "椭圆", circle = "圆形"
    case polygon = "多边形"
    case line = "直线", arrow = "箭头"
    public var closed: Bool { self != .line && self != .arrow }
}

public struct ShapeStyle: Codable, Sendable {
    public var kind: ShapeKind
    public var outline: Int
    public var fill: Int
    public var thickness: Int
    public var radius: Int
    public var sides = 6
    public var gradientEnd = 0
    public var vertical = true
    var reverseX = false, reverseY = false
    var insetX = 0, insetY = 0

    public init(_ kind: ShapeKind, outline: Int = 9, fill: Int = 0, thickness: Int = 1, radius: Int = 8) {
        self.kind = kind
        self.outline = outline
        self.fill = fill
        self.thickness = thickness
        self.radius = radius
    }

    var valid: Bool {
        StudioPage.colors.indices.contains(fill) && StudioPage.colors.indices.contains(outline)
            && (outline != 0 || (kind.closed && fill != 0))
            && (3...12).contains(sides) && StudioPage.colors.indices.contains(gradientEnd)
            && (1...15).contains(thickness) && (0...160).contains(radius)
            && (0...32).contains(insetX) && (0...32).contains(insetY)
    }

    func render(width w: Int, height h: Int, palette: [RGBA] = StudioPage.colors) -> Raster {
        var image = Raster(w,h)
        let color = palette[outline]
        let halfW = Double(w)/2, halfH = Double(h)/2
        if !kind.closed {
            let x0 = Double(min(insetX,(w-1)/2)), y0 = Double(min(insetY,(h-1)/2))
            let dx = Double(w-1)-2*x0, dy = Double(h-1)-2*y0
            let length = hypot(dx,dy)
            let shaft = Double(thickness)/2
            let head = min(length * 0.5, max(5,Double(thickness)*2.5))
            for y in 0..<h {
                for x in 0..<w {
                    let u = Double(reverseX ? w-1-x : x)-x0
                    let v = Double(reverseY ? h-1-y : y)-y0
                    let t = length > 0 ? (u*dx+v*dy)/length : 0
                    let d = length > 0 ? abs(u*dy-v*dx)/length : hypot(u,v)
                    let cap = max(0,-t,t-length)
                    let tip = kind == .arrow && t >= length-head && t <= length && d <= (length-t)*0.65
                    let distance = hypot(d,cap)
                    // An even-width stroke includes only one of the two equidistant edge pixels.
                    let signed = u*dy-v*dx
                    let edge = distance == shaft && (signed < 0 || (signed == 0 && t <= 0))
                    if distance < shaft || edge || tip { image.pixel(x,y,color) }
                }
            }
            return image
        }
        let ellipse = kind == .ellipse || kind == .circle
        let rx = kind == .circle ? min(halfW,halfH) : halfW
        let ry = kind == .circle ? min(halfW,halfH) : halfH
        let outer = kind == .rounded ? min(Double(radius),rx,ry) : 0
        func inside(_ x: Double, _ y: Double, _ inset: Double) -> Bool {
            let a = rx-inset, b = ry-inset
            guard a > 0, b > 0, x < a, y < b else { return false }
            if ellipse { return x*x/(a*a) + y*y/(b*b) <= 1 }
            let r = max(0,outer-inset)
            if r == 0 { return true }
            let dx = max(0,x-a+r), dy = max(0,y-b+r)
            return dx*dx+dy*dy <= r*r
        }
        // Each edge normal defines one half-plane of a regular polygon in unit coordinates.
        var edges: [(Double,Double,Double)] = []
        if kind == .polygon {
            for i in 0..<sides {
                let angle = Double(2*i+1)*Double.pi/Double(sides) - Double.pi/2
                let nx = cos(angle)/rx, ny = sin(angle)/ry
                let length = hypot(nx,ny)
                edges.append((nx/length,ny/length,cos(Double.pi/Double(sides))/length))
            }
        }
        func fillColor(_ x: Int, _ y: Int) -> RGBA {
            let a = palette[fill]
            guard fill != 0, gradientEnd != 0 else { return a }
            let b = palette[gradientEnd]
            let t = vertical ? y : x, n = max(1,(vertical ? h : w)-1)
            func blend(_ start: UInt8, _ end: UInt8) -> UInt8 {
                UInt8((Int(start)*(n-t) + Int(end)*t + n/2)/n)
            }
            return RGBA(blend(a.r,b.r),blend(a.g,b.g),blend(a.b,b.b))
        }
        for y in 0..<h {
            for x in 0..<w {
                let u = Double(x)+0.5-halfW, v = Double(y)+0.5-halfH
                let border: Bool
                if kind == .polygon {
                    var margin = Double.infinity
                    for (nx,ny,limit) in edges { margin = min(margin,limit-u*nx-v*ny) }
                    guard margin >= 0 else { continue }
                    border = outline != 0 && margin < Double(thickness)
                } else {
                    guard inside(abs(u),abs(v),0) else { continue }
                    border = outline != 0 && !inside(abs(u),abs(v),Double(thickness))
                }
                image.pixel(x,y,border ? color : fillColor(x,y))
            }
        }
        return image
    }
}

public extension PageLayer {
    mutating func restyle(_ value: ShapeStyle, on panel: Display) {
        guard let current = shape, current.kind == value.kind, value.valid else { return }
        var next = value
        if !value.kind.closed {
            let pad = value.kind == .arrow ? max(4,2*value.thickness) : value.thickness/2
            let oldX = min(current.insetX,(width-1)/2), oldY = min(current.insetY,(height-1)/2)
            next.insetX = min(pad,oldX + (panel.width-width)/2)
            next.insetY = min(pad,oldY + (panel.height-height)/2)
            let dx = next.insetX-oldX, dy = next.insetY-oldY
            width += 2*dx
            height += 2*dy
            move(toX:x-dx,y:y-dy,display:panel)
        }
        shape = next
    }

    func pixels(_ assets: [Asset], session: ControlSession? = nil) throws -> Raster {
        guard (1...320).contains(width), (1...320).contains(height) else { throw ProjectError.invalid }
        if let control { guard control.valid else { throw ProjectError.invalid }; return controlImage(control,session) }
        if let text { return try text.layout(assets,width:width,height:height).image }
        if let shape {
            guard shape.valid else { throw ProjectError.invalid }
            return shape.render(width:width,height:height,palette:palette)
        }
        guard let a = assets.first(where: { $0.id == source }) else { throw ProjectError.invalid }
        return a.raster.width == width && a.raster.height == height ? a.raster : a.raster.resized(width,height)
    }
}

public extension StudioPage {
    @discardableResult
    mutating func addShape(_ style: ShapeStyle, from a: (Int,Int), to b: (Int,Int)) -> UUID? {
        guard layers.count < 64, style.valid,
              [a,b].allSatisfy({ (0..<display.width).contains($0.0) && (0..<display.height).contains($0.1) })
        else { return nil }
        var s = style
        s.reverseX = b.0 < a.0
        s.reverseY = b.1 < a.1
        var w = abs(b.0-a.0)+1, h = abs(b.1-a.1)+1
        if s.kind == .circle { w = min(w,h); h = w }
        if !s.kind.closed {
            let pad = s.kind == .arrow ? max(4,2*s.thickness) : s.thickness/2
            s.insetX = min(pad,(display.width-w)/2)
            s.insetY = min(pad,(display.height-h)/2)
        }
        let layer = PageLayer(shape:s, x:(s.reverseX ? a.0-w+1 : a.0)-s.insetX,
                              y:(s.reverseY ? a.1-h+1 : a.1)-s.insetY,
                              width:w+2*s.insetX,height:h+2*s.insetY)
        layers.append(layer)
        return layer.id
    }

    func sampleInk(at point:(Int,Int), assets:[Asset]) throws -> Int {
        guard (0..<display.width).contains(point.0), (0..<display.height).contains(point.1)
        else { throw ProjectError.invalid }
        let pixel = try render(assets).pixel(point.0,point.1)
        func distance(_ i: Int) -> Int {
            let p = Self.colors[i]
            let r = Int(pixel.r)-Int(p.r), g = Int(pixel.g)-Int(p.g), b = Int(pixel.b)-Int(p.b)
            return r*r + g*g + b*b
        }
        return Self.colors.indices.dropFirst().min { distance($0) < distance($1) } ?? 1
    }
}

public extension ShapeStyle {
    /// Transfer paint only. Direction and line padding belong to the target.
    func painted(from source: ShapeStyle) -> ShapeStyle {
        guard source.valid else { return self }
        var result = self
        result.thickness = source.thickness
        result.outline = source.outline
        if kind.closed && source.kind.closed {
            result.fill = source.fill
            result.gradientEnd = source.gradientEnd
            result.vertical = source.vertical
        } else if result.outline == 0 {
            result.outline = source.fill
        }
        return result
    }

    mutating func reverseDirection() {
        if kind == .arrow {
            reverseX.toggle()
            reverseY.toggle()
        } else if kind.closed && fill != 0 && gradientEnd != 0 {
            let start = fill
            fill = gradientEnd
            gradientEnd = start
        }
    }
}

public extension StudioPage {
    /// The editor passes the expanded selection so a group is handled in one edit.
    @discardableResult
    mutating func applyPaint(_ source: ShapeStyle, to ids: Set<UUID>) -> Int {
        guard source.valid else { return 0 }
        let panel = display
        var changed = 0
        for i in layers.indices {
            let layer = layers[i]
            guard ids.contains(layer.id), layer.editable, let old = layer.shape else { continue }
            let next = old.painted(from:source)
            guard old.outline != next.outline || old.thickness != next.thickness ||
                old.fill != next.fill || old.gradientEnd != next.gradientEnd ||
                old.vertical != next.vertical else { continue }
            layers[i].restyle(next,on:panel)
            changed += 1
        }
        return changed
    }
}
