import Foundation

public extension Asset {
    var libraryTitle: String {
        if kind == .screen {
            if name == "boot" { return "开机画面" }
            if name == "standby" { return "待机时钟" }
            return Catalog.chineseTitles[name] ?? name
        }
        if kind == .glyph {
            let code = id < 128 ? id : id & 0x1fffff
            if code == 32 { return "空格" }
            if let scalar = UnicodeScalar(code), code > 32 { return String(scalar) }
        }
        return name
    }
}

public struct ResourceLibrary {
    public static let home = "浏览"
    public static let all = "全部资源"
    public static let queue = "已勾选"
    public let categories: [String]
    public let groups: [String:[Asset]]
    public let items: [Asset]
    public let shelves: Bool

    public init(_ assets: [Asset], category: String, query: String, selected: Set<UInt32>) {
        let grouped = Dictionary(grouping:assets,by: \.category)
        let order = ["整屏模板","我的组件","导入图片","自定义资源","UI 控件","门锁安全",
                     "开机动画","系统状态","交互导航","多媒体与功能","中文常用字库","ASCII 字库","Unicode 字库"]
        let names = order.filter { grouped[$0] != nil } + grouped.keys.filter { !order.contains($0) }.sorted()
        categories = names
        groups = grouped
        let term = query.trimmingCharacters(in:.whitespacesAndNewlines)
        shelves = category == Self.home && term.isEmpty
        let pool: [Asset]
        switch category {
        case Self.home: pool = names.flatMap { grouped[$0] ?? [] }
        case Self.all: pool = assets
        case Self.queue: pool = assets.filter { selected.contains($0.id) }
        default: pool = grouped[category] ?? []
        }
        let hex = term.lowercased().hasPrefix("0x") ? UInt32(term.dropFirst(2),radix:16) : nil
        items = term.isEmpty ? pool : pool.filter {
            $0.id == hex || $0.libraryTitle.localizedCaseInsensitiveContains(term)
                || $0.name.localizedCaseInsensitiveContains(term) || $0.category.localizedCaseInsensitiveContains(term)
        }
    }
}
