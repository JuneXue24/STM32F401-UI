import Foundation

public enum ControlKind: String, Codable, CaseIterable, Sendable {
    case pin = "密码框", keypad = "数字键盘", button = "跳转按钮", progress = "进度条"

    var dimensions: (Int,Int) {
        switch self {
        case .pin: return (144,20)
        case .keypad: return (192,144)
        case .button: return (144,36)
        case .progress: return (180,10)
        }
    }
}

public struct PanelControl: Codable, Sendable {
    public let kind: ControlKind
    public var target: UInt32?
    public var boardKey: String? // nil = automatic, empty = disconnected
    public var percent = 50
    public var caption = "NEXT"
    public var accent = 9
    public var profile: ButtonProfile?

    public init(_ kind: ControlKind) { self.kind = kind }

    var valid: Bool {
        (1..<StudioPage.colors.count).contains(accent) && (0...100).contains(percent)
            && (1...10).contains(caption.utf8.count) && caption.utf8.allSatisfy { (32...126).contains($0) }
            && !caption.allSatisfy(\.isWhitespace)
            && (profile == nil || kind == .button || kind == .keypad)
            && (boardKey == nil || (kind == .button && (boardKey == "" || SmartLockKey.buttons.contains(boardKey ?? ""))))
            && (target == nil || kind == .button || kind == .keypad)
    }

    func draw(entered: Int, pressed: Int?, custom: RGBTheme? = nil) -> Raster {
        let (w,h) = kind.dimensions
        var image = Raster(w,h)
        let color = (custom?.colors ?? StudioPage.colors)[accent]
        let contrast: RGBA = custom != nil ? color.readableInk : Int(color.r)*3 + Int(color.g)*6 + Int(color.b) > 1450 ? .black : .white
        func key(_ title: String, _ index: Int, _ x: Int, _ y: Int, _ width: Int, _ primary: Bool) {
            let down = pressed == index
            let fill = down ? 1 : primary ? accent : 8
            let face = ShapeStyle(.rounded,outline:down ? 1 : accent,fill:fill,radius:profile?.radius ?? 8)
            var keyColors = StudioPage.colors
            if !down { keyColors[accent] = color }
            image.blit(face.render(width:width,height:32,palette:keyColors),x,y)
            image.text(title,x+(width-title.count*12+2)/2,y+(down ? 11 : 9),2,down ? .black : primary ? contrast : .white)
        }
        switch kind {
        case .pin:
            for i in 0..<6 { image.circle(12+i*24,10,6,color,1,filled:i<entered) }
        case .progress:
            image.fill(0,0,w,h,RGBA(52,66,82))
            if percent > 0 { image.fill(0,0,w*percent/100,h,color) }
        case .button:
            key(caption,0,0,2,w,true)
        case .keypad:
            for (i,title) in ["1","2","3","4","5","6","7","8","9","DEL","0","OK"].enumerated() {
                key(title,i,i%3*64+2,i/3*36+2,60,i == 11)
            }
        }
        return image
    }
}

public struct ControlHit: Equatable, Sendable {
    let layer: UUID
    let key: Int
}

public struct ControlSession: Sendable {
    public private(set) var count = 0
    public var pressed: ControlHit?
    public var progress: Int?
    public private(set) var message = "仅模拟位数，不记录输入内容"
    public init() {}

    public mutating func release(_ hit: ControlHit?, on page: StudioPage) -> UInt32? {
        defer { pressed = nil }
        guard let hit, hit == pressed,
              let control = page.layers.first(where: { $0.visible && $0.id == hit.layer })?.control else { return nil }
        if control.kind == .keypad {
            if hit.key == 9 { count = max(0,count-1) }
            else if hit.key == 11 {
                guard count == 6 else { message = "请先输入 6 位"; return nil }
            } else { count = min(6,count+1) }
            if hit.key != 11 { message = "已输入 \(count) / 6 位"; return nil }
        } else if control.kind != .button { return nil }
        guard let target = control.target else { message = "请在图层属性中设置目标页"; return nil }
        count = 0
        progress = nil
        message = "已跳转 · 仅演示页面流程"
        return target
    }
}

extension PageLayer {
    public init(control: PanelControl, display: Display = .smartLock) {
        source = UInt32.max-2
        self.control = control
        let (w,h) = control.kind.dimensions
        let scale = min(1,Double(display.width-12)/Double(w),Double(display.height-12)/Double(h))
        width = Int(Double(w)*scale)
        height = Int(Double(h)*scale)
        x = (display.width-width)/2
        y = (display.height-height)/2
    }

    func controlImage(_ control: PanelControl, _ session: ControlSession?) -> Raster {
        let pressed = session?.pressed
        var preview = control
        if let percent = session?.progress { preview.percent = min(100,max(0,percent)) }
        return preview.draw(entered:session?.count ?? 0,pressed:pressed?.layer == id ? pressed?.key : nil,custom:customColors)
            .resized(width,height)
    }
}

extension StudioPage {
    public func controlHit(x: Int, y: Int, assets: [Asset]) -> ControlHit? {
        guard (0..<display.width).contains(x), (0..<display.height).contains(y),
              !showInk || ink[y*display.width+x] == 0 else { return nil }
        for layer in layers.reversed() where layer.visible {
            let dx = x-layer.x, dy = y-layer.y
            guard (0..<layer.width).contains(dx), (0..<layer.height).contains(dy),
                  let image = try? layer.pixels(assets), image.pixel(dx,dy).a > 0 else { continue }
            guard let control = layer.control else { return nil }
            switch control.kind {
            case .button: return ControlHit(layer:layer.id,key:0)
            case .keypad:
                let column = dx*192/layer.width/64
                let row = dy*144/layer.height/36
                return ControlHit(layer:layer.id,key:row*3+column)
            default: return nil
            }
        }
        return nil
    }
}

public extension ControlSession {
    // Simulate a debounced press. Only the count survives between presses.
    mutating func boardPress(_ key: String, page: UInt32, mapping: [SmartLockKey], approved: Bool) -> UInt32? {
        guard SmartLockKey.buttons.contains(key),
              let item = mapping.first(where: { $0.binding.page == page && ($0.key == key || $0.key == "keypad") })
        else { message = "本页未分配此键"; return nil }
        if item.key == "keypad" {
            if key == "#" {
                guard count == 6 else { message = "请先输入 6 位"; return nil }
                count = 0
                guard item.binding.target != nil else { message = "未连接目标页"; return nil }
                guard approved else { message = "模拟验证未通过，输入已清空"; return nil }
            } else {
                if key == "*" { count = max(0,count-1) }
                else if count < 6 { count += 1 }
                else { message = "已满 6 位，请按 # 确认"; return nil }
                message = "已输入 \(count) / 6 位"
                return nil
            }
        }
        guard let target = item.binding.target else { message = "未连接目标页"; return nil }
        count = 0
        message = "已跳转 · 仅模拟"
        return target
    }
}
