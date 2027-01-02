import Foundation

public enum FlashScope: String, CaseIterable, Sendable {
    case library, page, pages, runtime, movie
    public var title: String {
        switch self {
        case .library: return "资源库选集"
        case .page: return "当前页面"
        case .pages: return "全部页面"
        case .runtime: return "STM32 运行时"
        case .movie: return "动画包"
        }
    }
}

public enum FlashError: LocalizedError {
    case address, movie, region
    public var errorDescription: String? {
        switch self {
        case .address: return "起始地址须在 000000 至 7FF000 之间，并按 4 KiB 对齐。"
        case .movie: return "工程中没有动画帧。"
        case .region: return "保留区应位于芯片范围内，结束地址须大于起始地址。"
        }
    }
}

public struct FlashUsage: Encodable, Sendable, Identifiable {
    public let id: String
    public var count = 0
    public var rawBytes = 0
    public var storedBytes = 0
    public var sharedCount = 0
    public var sharedBytes = 0
}

public struct FlashReport: Encodable, Sendable {
    public static let capacity = 0x800000
    public static let sector = 4096
    public static let page = 256
    public let scope: String
    public let delta: Bool?
    public let base: Int
    public let headerAndIndex: Int
    public let originalBytes: Int
    public let compressedBytes: Int
    public let groups: [FlashUsage]
    public let fonts: [FlashUsage]
    public let entries: [PackEntry]
    public let resources: [FlashResource]

    public func layout(compact: Bool) -> FlashLayout {
        FlashLayout(base:base,bytes:compact ? compressedBytes : originalBytes)
    }

    public func json(reservations:[FlashReservation] = []) throws -> Data {
        struct Output: Encodable {
            let reservations: [FlashReservation]
            let availableBytes: Int
            let candidateRanges: [FlashGap]
            let suggestedUIF1Base, suggestedUIF2Base: Int?
            let report: FlashReport
            let uif1: FlashLayout
            let uif2: FlashLayout
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        return try encoder.encode(Output(reservations:reservations,
            availableBytes:FlashPlan.capacity(at:base,avoiding:reservations),
            candidateRanges:FlashPlan.gaps(from:base,avoiding:reservations),
            suggestedUIF1Base:FlashPlan.firstFit(from:base,bytes:originalBytes,avoiding:reservations),
            suggestedUIF2Base:FlashPlan.firstFit(from:base,bytes:compressedBytes,avoiding:reservations),
            report:self,uif1:layout(compact:false),uif2:layout(compact:true)))
    }
}

public struct FlashLayout: Encodable, Sendable {
    public let base, bytes, endExclusive, pages, sectors, eraseEndExclusive, remainingBytes, overflowBytes: Int
    init(base:Int, bytes:Int) {
        self.base = base
        self.bytes = bytes
        endExclusive = base + bytes
        pages = (bytes + FlashReport.page - 1) / FlashReport.page
        sectors = (bytes + FlashReport.sector - 1) / FlashReport.sector
        eraseEndExclusive = base + sectors * FlashReport.sector
        remainingBytes = max(0,FlashReport.capacity - eraseEndExclusive)
        overflowBytes = max(0,endExclusive - FlashReport.capacity)
    }

    /// Half-open ranges. Erasing the final sector can touch data outside the BIN.
    public func conflict(start:Int,end:Int) throws -> String? {
        guard start >= 0, start < end, end <= FlashReport.capacity else { throw FlashError.region }
        guard start < eraseEndExclusive && end > base else { return nil }
        return start < endExclusive ? "写入范围重叠" : "末扇区擦除范围重叠"
    }
}

public extension StudioProject {
    func runtimeAssets() throws -> [Asset] {
        try pageAssets(compact:true) + assets.filter { $0.kind == .glyph }
    }

    func flashReport(_ scope: FlashScope, delta: Bool = true) throws -> FlashReport {
        // A blocked base must still allow inspection and selection of a new location.
        var preview = self
        try preview.setFlashReservations([])
        guard preview.partition > 0, let address = UInt32(baseHex,radix:16) else { throw FlashError.address }
        let items: [Asset]
        let mode: PixelFormat?
        switch scope {
        case .library:
            items = chosen
            mode = PixelFormat.allCases.first { $0.label == format }
        case .page:
            items = [try pageAsset()]
            mode = .rgb565
        case .pages:
            items = try preview.pageAssets(compact:true)
            mode = .rgb565
        case .runtime:
            items = try preview.runtimeAssets()
            mode = nil
        case .movie:
            guard !movie.isEmpty else { throw FlashError.movie }
            items = try AnimationCompiler.patches(movie,delta:delta)
            mode = .rgb565
        }
        // Allow over-capacity reports without relaxing the actual export limit.
        let manifest = try Pack.compressed(items,format:mode,capacity:Int(UInt32.max),baseAddress:address).1
        var groups = [String:FlashUsage]()
        var fonts = [String:FlashUsage]()
        let index = Pack.headerSize + Pack.entrySize * manifest.entries.count
        var raw = index
        var resources = [FlashResource]()
        for entry in manifest.entries {
            var fontTitle: String?
            let name: String
            switch ResourceKind(rawValue:entry.kind) {
            case .glyph:
                name = "字库"
                let slot = Int((entry.id >> 21) & 511)
                fontTitle = entry.id >> 30 == 1 && faces.indices.contains(slot)
                    ? "槽 \(slot) · \(faces[slot].name) · \(faces[slot].size) px" : "默认字库"
            case .icon: name = "图标"
            case .component: name = "组件"
            case .screen: name = "页面"
            case .animation: name = "动画"
            case .image: name = "图片"
            case nil: throw PackError.invalid
            }
            let item = FlashResource(entry:entry,group:name,base:Int(address),rawOffset:raw)
            resources.append(item)
            raw += item.rawBytes
            if let title = fontTitle { fonts[title,default:FlashUsage(id:title)].add(item) }
            groups[name,default:FlashUsage(id:name)].add(item)
        }
        guard raw == manifest.originalBytes,
              groups.values.reduce(index,{ $0 + $1.storedBytes }) == manifest.totalBytes else { throw PackError.invalid }
        return FlashReport(scope:scope.rawValue,delta:scope == .movie ? delta : nil,base:Int(address),
                           headerAndIndex:index,originalBytes:raw,compressedBytes:manifest.totalBytes,
                           groups:groups.values.sorted { $0.id < $1.id },fonts:fonts.values.sorted { $0.id < $1.id },
                           entries:manifest.entries,resources:resources)
    }
}

private extension FlashUsage {
    mutating func add(_ item: FlashResource) {
        count += 1
        rawBytes += item.rawBytes
        storedBytes += item.storedBytes
        if item.entry.sharedWith != nil {
            sharedCount += 1
            sharedBytes += (Int(item.entry.length) + 3) & ~3
        }
    }
}

public struct FlashReservation: Hashable, Sendable, Encodable {
    enum CodingKeys: String, CodingKey { case start, endExclusive }
    public let start: Int
    public let endExclusive: Int

    public init(start: String, end: String) throws {
        func parse(_ value: String) -> Int? {
            let text = value.trimmingCharacters(in:.whitespacesAndNewlines)
            let digits = text.lowercased().hasPrefix("0x") ? text.dropFirst(2) : text[...]
            guard (1...8).contains(digits.count), digits.allSatisfy({ $0.isHexDigit }) else { return nil }
            return Int(digits,radix:16)
        }
        guard let a = parse(start), let b = parse(end), a < b, b <= FlashReport.capacity else {
            throw FlashError.region
        }
        self.start = a
        endExclusive = b
    }

    public func overlaps(_ other: Self) -> Bool {
        start < other.endExclusive && other.start < endExclusive
    }
}
