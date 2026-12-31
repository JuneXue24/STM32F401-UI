import Foundation

public enum LayerFilter: String, CaseIterable, Sendable {
    case all = "全部", visible = "可见", hidden = "隐藏", locked = "锁定", grouped = "组合"
    func matches(_ layer: PageLayer) -> Bool {
        switch self {
        case .all: return true
        case .visible: return layer.visible
        case .hidden: return !layer.visible
        case .locked: return layer.isLocked
        case .grouped: return layer.groupID != nil
        }
    }
}

public struct LayerEntry: Identifiable {
    public let layer: PageLayer
    public let title: String
    public let symbol: String
    public var id: UUID { layer.id }
}

public extension StudioPage {
    func layerEntries(assets: [Asset], filter: LayerFilter, query: String) -> [LayerEntry] {
        let term = query.trimmingCharacters(in:.whitespacesAndNewlines)
        let sources = Set(layers.map(\.source))
        var lookup = [UInt32:Asset]()
        for asset in assets where sources.contains(asset.id) { lookup[asset.id] = asset }
        return layers.reversed().compactMap { layer in
            guard filter.matches(layer) else { return nil }
            let asset = lookup[layer.source]
            let original: String
            let icon: String
            if let text = layer.text {
                original = text.content
                icon = "textformat"
            } else if let control = layer.control {
                original = control.kind.rawValue
                icon = "switch.2"
            } else if let shape = layer.shape {
                original = shape.kind.rawValue
                icon = "square.on.circle"
            } else {
                original = asset?.libraryTitle ?? "缺少素材"
                icon = asset?.kind == .glyph ? "character.book.closed" : "photo"
            }
            let title = layer.label ?? original
            let fields = [title,original,asset?.name ?? "",asset?.category ?? ""]
            guard term.isEmpty || fields.contains(where: { $0.localizedCaseInsensitiveContains(term) }) else { return nil }
            return LayerEntry(layer:layer,title:title,symbol:icon)
        }
    }
}

public extension PanelControl {
    func thumbnail() throws -> Raster {
        guard valid else { throw ProjectError.invalid }
        return draw(entered:0,pressed:nil)
    }
}
