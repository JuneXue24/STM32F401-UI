import Foundation

public extension StudioPage {
    /// Capture visible artwork without the panel background or runtime fields.
    func componentImage(_ assets: [Asset]) throws -> Raster? {
        let source = try composite(assets, transparent: true)
        var left = source.width, top = source.height, right = -1, bottom = -1
        for y in 0..<source.height {
            for x in 0..<source.width where source.pixel(x, y).a != 0 {
                left = min(left, x)
                top = min(top, y)
                right = max(right, x)
                bottom = max(bottom, y)
            }
        }
        guard right >= left else { return nil }
        var image = Raster(right - left + 1, bottom - top + 1)
        for y in 0..<image.height {
            for x in 0..<image.width {
                image.pixel(x, y, source.pixel(left + x, top + y))
            }
        }
        return image
    }
}

public extension StudioProject {
    var components: [Asset] { assets.filter { $0.kind == .component } }

    func availableComponentName(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return (1...48).contains(trimmed.count) &&
            !components.contains { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }
    }

    @discardableResult
    mutating func saveComponent(named name: String) throws -> UInt32 {
        guard availableComponentName(name), let image = try page.componentImage(assets)
        else { throw ProjectError.invalid }
        return try add(name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                       category: "我的组件", kind: .component, raster: image)
    }

    @discardableResult
    mutating func insertComponent(_ id: UInt32) throws -> UUID {
        guard page.layers.count < 64,
              let asset = components.first(where: { $0.id == id }) else { throw ProjectError.invalid }
        let layer = PageLayer(asset, display: display)
        page.layers.append(layer)
        return layer.id
    }
}
