import Foundation

public struct PageRoute: Identifiable, Sendable {
    public struct Key: Hashable, Sendable {
        let sheet: UInt32
        let layer: UUID
    }
    public var id: Key { Key(sheet:source,layer:layer.id) }
    public let source: UInt32
    public let layer: PageLayer
    public var target: UInt32? { layer.control?.target }
    public var caption: String {
        layer.label ?? (layer.control?.kind == .keypad ? "键盘 OK" : layer.control?.caption ?? "")
    }
}

public extension StudioProject {
    var pageRoutes: [PageRoute] {
        sheets.flatMap { sheet in
            sheet.content.layers.reversed().compactMap { layer -> PageRoute? in
                guard let control = layer.control, control.kind == .button || control.kind == .keypad else { return nil }
                return PageRoute(source:sheet.id,layer:layer)
            }
        }
    }

    @discardableResult
    mutating func createFromTemplate(_ id: UInt32) -> Bool {
        guard canCreatePage, let asset = assets.first(where:{ $0.id == id && $0.kind == .screen }) else { return false }
        newPage()
        title = asset.libraryTitle
        var layer = PageLayer(asset,display:display)
        layer.width = min(display.width,display.height)
        layer.height = layer.width
        layer.move(toX:(display.width-layer.width)/2,y:(display.height-layer.height)/2,display:display)
        page.layers = [layer]
        return true
    }
}
