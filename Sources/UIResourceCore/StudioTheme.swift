import Foundation

public enum ButtonProfile: String, Codable, CaseIterable, Sendable {
    case square = "直角", rounded = "圆角", capsule = "胶囊"
    var radius: Int {
        switch self { case .square: return 0; case .rounded: return 8; case .capsule: return 16 }
    }
}

public enum StudioTheme: String, Codable, CaseIterable, Sendable {
    case lagoon = "深海青", amber = "琥珀黑", glacier = "冰川蓝", mint = "薄荷绿", coral = "珊瑚红"
    public var background: Int {
        switch self { case .lagoon,.coral: return 8; case .glacier: return 1; default: return 2 }
    }
    public var foreground: Int { background == 1 ? 8 : 1 }
    public var accent: Int {
        switch self {
        case .lagoon: return 9
        case .amber: return 7
        case .glacier: return 3
        case .mint: return 4
        case .coral: return 5
        }
    }
    public var profile: ButtonProfile {
        switch self {
        case .amber: return .square
        case .mint,.glacier: return .rounded
        case .lagoon,.coral: return .capsule
        }
    }
}

public struct ThemeOptions: Codable, Equatable, Sendable {
    public var custom: RGBTheme?
    private var roles: StudioTheme { custom == nil ? theme : .lagoon }
    public var theme: StudioTheme
    public var profile: ButtonProfile
    public var preserveStatus = true
    public var tintIcons = true
    public var includeShapes = true

    public init(_ theme: StudioTheme) {
        self.theme = theme
        self.profile = theme.profile
    }

    private func accent(_ old: Int) -> Int {
        if old == 0 || (preserveStatus && (old == 4 || old == 5)) { return old }
        return roles.accent
    }

    fileprivate func apply(to page: inout StudioPage, icons: Set<UInt32>) {
        page.themeOptions = custom == nil ? nil : self
        page.background = roles.background
        var fields = page.fields
        for i in fields.indices where fields[i].enabled { fields[i].color = roles.foreground }
        if fields.contains(where: { $0.enabled }) { page.fields = fields }
        for i in page.layers.indices where page.layers[i].editable {
            var layer = page.layers[i]
            guard layer.control != nil || layer.text != nil || (layer.shape != nil && includeShapes)
                || (tintIcons && icons.contains(layer.source)) else { continue }
            layer.customColors = custom
            if var control = layer.control {
                control.accent = control.kind == .progress ? accent(control.accent) : roles.accent
                if control.kind == .button || control.kind == .keypad {
                    control.profile = profile == .rounded ? nil : profile
                }
                layer.control = control
            } else if var shape = layer.shape, includeShapes {
                shape.outline = accent(shape.outline)
                shape.fill = accent(shape.fill)
                if shape.gradientEnd != 0 {
                    shape.gradientEnd = shape.fill == roles.foreground ? roles.accent : roles.foreground
                }
                layer.shape = shape
            } else if layer.text != nil || (tintIcons && icons.contains(layer.source)) {
                // SmartHome status icons sit over a filled badge, not over the page background.
                let x = layer.x + layer.width/2, y = layer.y + layer.height/2
                let backing = page.layers[..<i].reversed().first { item in
                    guard item.visible, let shape = item.shape, shape.kind.closed, shape.fill != 0 else { return false }
                    return x >= item.x && x < item.x+item.width && y >= item.y && y < item.y+item.height
                }
                if let backing {
                    let c = backing.palette[backing.shape?.fill ?? 0]
                    layer.customColors = nil
                    layer.tint = Int(c.r)*3 + Int(c.g)*6 + Int(c.b) > 1450 ? 2 : 1
                } else {
                    layer.tint = layer.text != nil ? roles.foreground : roles.accent
                }
            }
            page.layers[i] = layer
        }
    }
}

public extension StudioProject {
    /// Work on a value copy so switching presets never compounds edits.
    func themed(_ options: ThemeOptions, allPages: Bool) -> StudioProject {
        var copy = self
        let icons = Set(assets.lazy.filter { $0.kind == .icon }.map(\.id))
        for sheet in sheets where allPages || sheet.id == active {
            copy.selectPage(sheet.id)
            options.apply(to:&copy.page,icons:icons)
        }
        copy.selectPage(active)
        return copy
    }
}
