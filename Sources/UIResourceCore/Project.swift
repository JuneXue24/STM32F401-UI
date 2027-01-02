import Foundation

public enum ProjectError: LocalizedError {
    case version, invalid, capacity
    public var errorDescription: String? {
        switch self {
        case .version: return "工程版本不受支持，请升级软件"
        case .invalid: return "工程数据无效，请检查资源 ID、图像和导出设置"
        case .capacity: return "工程超过 64 MiB 自定义像素或 8192 项上限，请分成多个工程"
        }
    }
}

public struct StudioProject: Sendable {
    public static let defaults = Catalog.all()
    public struct Sheet: Identifiable, Codable, Sendable {
        public let id: UInt32
        public var title: String
        public var content: StudioPage
    }
    public struct Face: Codable, Hashable, Sendable {
        public let name: String
        public let size: Int
    }
    public private(set) var sheets = [Sheet(id:StudioPage.pageID,title:"custom_page",content:StudioPage())]
    public private(set) var active = StudioPage.pageID
    public static let homeDelays = [0,5,10,15,30,60,120,300]
    public private(set) var homeDelay = 0
    @discardableResult
    public mutating func setHomeDelay(_ seconds: Int) -> Bool {
        guard Self.homeDelays.contains(seconds) else { return false }
        homeDelay = seconds
        return true
    }
    var eventTargets: [String:UInt32] = [:]
    private var nextPage = StudioPage.pageID + 1
    public private(set) var faces: [Face] = []
    public private(set) var labelFontSlot: Int?

    @discardableResult
    public mutating func selectLabelFont(_ slot: Int?) -> Bool {
        if let slot, !faces.indices.contains(slot) { return false }
        labelFontSlot = slot
        return true
    }

    public func previewValues(_ input: PreviewValues = PreviewValues()) -> PreviewValues {
        var values = input
        values.labelFontSlot = labelFontSlot
        return values
    }
    private var current: Int { sheets.firstIndex { $0.id == active } ?? 0 }
    public var page: StudioPage {
        get { sheets[current].content }
        set { let i = current; sheets[i].content = newValue }
    }
    public var title: String {
        get { sheets[current].title }
        set { let i = current; sheets[i].title = String(newValue.prefix(64)) }
    }
    public var display: Display { sheets[0].content.display }
    public var singleBytes: Int { 64 + display.frameBytes }
    public var pageBytes: Int { 32 + sheets.count * (32 + display.frameBytes) }
    public mutating func resizePages(to target:Display) {
        guard target != display else { return }
        sheets = sheets.map { Sheet(id:$0.id,title:$0.title,content:$0.content.fitted(to:target)) }
    }
    public mutating func selectPage(_ id:UInt32) {
        if sheets.contains(where:{ $0.id == id }) { active = id }
    }
    public var canCreatePage: Bool { sheets.count < 32 && nextPage < 0x04000000 }

    /// Position is the destination's index before removing the source.
    @discardableResult
    public mutating func movePage(_ id: UInt32, onto destination: UInt32) -> Bool {
        guard id != destination, let from = sheets.firstIndex(where:{ $0.id == id }),
              let to = sheets.firstIndex(where:{ $0.id == destination }) else { return false }
        let item = sheets.remove(at:from)
        sheets.insert(item,at:to)
        return true
    }

    @discardableResult
    public mutating func setRoute(_ route: PageRoute, to target: UInt32?) -> Bool {
        guard target == nil || sheets.contains(where:{ $0.id == target }),
              let i = sheets.firstIndex(where:{ $0.id == route.source }),
              let j = sheets[i].content.layers.firstIndex(where:{ $0.id == route.layer.id }),
              !sheets[i].content.layers[j].isLocked,
              let kind = sheets[i].content.layers[j].control?.kind,
              kind == .keypad || kind == .button else { return false }
        sheets[i].content.layers[j].control?.target = target
        return true
    }

    public mutating func newPage(copy:Bool = false) {
        guard canCreatePage else { return }
        let content = copy ? page : StudioPage(display:display)
        let name = copy ? String(title.prefix(54)) + " 副本" : "页面 \(nextPage - StudioPage.pageID + 1)"
        sheets.append(Sheet(id:nextPage,title:name,content:content))
        active = nextPage
        nextPage += 1
    }
    private static func validLinks(_ list: [Sheet]) -> Bool {
        let ids = Set(list.map(\.id))
        return list.allSatisfy { sheet in
            sheet.content.layers.allSatisfy { $0.control?.target.map(ids.contains) ?? true }
        }
    }

    public mutating func deletePage() {
        guard sheets.count > 1 else { return }
        let i = current
        let removed = sheets.remove(at:i).id
        eventTargets = eventTargets.filter { $0.value != removed }
        for j in sheets.indices {
            for k in sheets[j].content.layers.indices where sheets[j].content.layers[k].control?.target == removed {
                sheets[j].content.layers[k].control?.target = nil
            }
        }
        active = sheets[min(i,sheets.count-1)].id
    }

    // Each persistent face slot reserves 21 bits for the Unicode scalar.
    @discardableResult
    public mutating func setGlyph(_ scalar:Unicode.Scalar, font:String, size:Int,
                                  raster:Raster, advance:UInt16) throws -> UInt32 {
        guard !font.isEmpty, (8...64).contains(size) else { throw ProjectError.invalid }
        let face = Face(name:font,size:size)
        let slot = faces.firstIndex(of:face) ?? faces.count
        guard slot < 512 else { throw ProjectError.capacity }
        let id = 0x40000000 | (UInt32(slot) << 21) | scalar.value
        let name = String(format:"U_%04X",scalar.value) + "_\(size)px_\(font)"
        let fresh = slot == faces.count
        if fresh { faces.append(face) }
        do {
            try put(Asset(id:id,name:name,category:"Unicode 字库",kind:.glyph,raster:raster,advance:advance))
        } catch {
            if fresh { faces.removeLast() }
            throw error
        }
        return id
    }
    public var movie: [MovieFrame] = []
    public var selected = Set<UInt32>()
    public var format = "自动"
    public var baseHex = "200000"
    public var fontName = ""
    public var glyphSize = 24
    public var chars = "开锁成功失败请输入密码指纹刷卡设置返回确认取消电量不足管理员用户删除添加"
    public var imageSize = 240
    public private(set) var assets = StudioProject.defaults
    private var changed = Set<UInt32>()
    private var nextID: UInt32 = 0x01000000
    private var byteCount = 0

    public init() {}

    public var chosen: [Asset] {
        selected.isEmpty ? assets : assets.filter { selected.contains($0.id) }
    }

    public private(set) var flashReservations: [FlashReservation] = []

    public mutating func setFlashReservations(_ regions:[FlashReservation]) throws {
        guard regions.count <= 64, Set(regions).count == regions.count else { throw FlashError.region }
        flashReservations = regions.sorted {
            ($0.start,$0.endExclusive) < ($1.start,$1.endExclusive)
        }
    }

    public var partition: Int {
        guard let base = UInt32(baseHex, radix: 16), base < 0x800000, base % 4096 == 0 else { return 0 }
        return FlashPlan.capacity(at:Int(base),avoiding:flashReservations)
    }

    @discardableResult
    public mutating func add(name: String, category: String, kind: ResourceKind, raster: Raster) throws -> UInt32 {
        let id = nextID
        guard id < 0x02000000 else { throw ProjectError.capacity }
        try put(Asset(id: id, name: name, category: category, kind: kind, raster: raster))
        return id
    }

    public mutating func put(_ a: Asset) throws {
        let id = a.id
        let variant = id >= 0x40000000 && id < 0x80000000 &&
            Int((id >> 21) & 511) < faces.count && UnicodeScalar(id & 0x1FFFFF) != nil
        let glyph = variant || (32...126).contains(id) ||
            (id >= 0x20000080 && UnicodeScalar(id - 0x20000000) != nil)
        guard !a.name.isEmpty, !a.category.isEmpty,
              (glyph && a.kind == .glyph) ||
              ((0x01000000..<0x02000000).contains(id) && [.component,.icon,.image].contains(a.kind))
        else { throw ProjectError.invalid }
        let index = assets.firstIndex { $0.id == id }
        let old = changed.contains(id) ? (index.map { assets[$0].raster.bytes.count } ?? 0) : 0
        let total = byteCount - old + a.raster.bytes.count
        guard total <= 64 * 1024 * 1024, changed.contains(id) || changed.count < 8192
        else { throw ProjectError.capacity }
        if let index { assets[index] = a } else { assets.append(a) }
        changed.insert(id)
        byteCount = total
        if !glyph { nextID = max(nextID, id + 1) }
    }

    private struct Record: Codable {
        var id: UInt32
        var name, category: String
        var kind: ResourceKind
        var width, height: Int
        var rgba: Data
        var advance: UInt16
        var crc: UInt32
    }
    private struct Archive: Codable {
        var version: Int
        var selected: [UInt32]
        var format, baseHex, fontName, chars: String
        var glyphSize, imageSize: Int
        var records: [Record]
        var page: StudioPage?
        var inkCRC: UInt32?
        var sheets: [Sheet]?
        var inkChecks: [UInt32]?
        var active, nextPage: UInt32?
        var faces: [Face]?
        var labelFontSlot: Int?
        var flashReservations: [FlashReservation]?
        var homeDelay: Int?
        var eventTargets: [String:UInt32]?
        var movie: [MovieFrame]?
    }

    public func encoded() throws -> Data {
        let records = assets.filter { changed.contains($0.id) }.map { a -> Record in
            let data = Data(a.raster.bytes)
            return Record(id:a.id, name:a.name, category:a.category, kind:a.kind,
                          width:a.raster.width, height:a.raster.height, rgba:data,
                          advance:a.advance, crc:Pack.crc32(data))
        }
        guard Self.validLinks(sheets), sheets.allSatisfy({ $0.content.display == display }) else { throw ProjectError.invalid }
        for sheet in sheets { try sheet.content.validate(assets:assets) }
        if !movie.isEmpty { try AnimationCompiler.validate(movie) }
        let live = sheets.contains { $0.content.fields.contains { $0.enabled } }
        let hasShapes = sheets.contains { $0.content.layers.contains { $0.shape != nil } }
        let hasText = sheets.contains { $0.content.layers.contains { $0.text != nil } }
        let controls = sheets.contains { $0.content.layers.contains { $0.control != nil } }
        let customKeys = sheets.contains { $0.content.layers.contains { $0.control?.boardKey != nil } }
        let styled = sheets.contains { $0.content.layers.contains { $0.control?.profile != nil } }
        let customPalette = sheets.contains { $0.content.usesCustomTheme }
        let archive = Archive(version:!flashReservations.isEmpty ? 16 : labelFontSlot != nil ? 15 : customPalette ? 14 : styled ? 13 : homeDelay > 0 ? 12 : !eventTargets.isEmpty ? 11 : customKeys ? 10 : controls ? 9 : hasText ? 8 : hasShapes ? 7 : display != .smartLock ? 6 : (live ? 5 : (movie.isEmpty ? 3 : 4)), selected:selected.sorted(), format:format, baseHex:baseHex,
                              fontName:fontName, chars:chars, glyphSize:glyphSize,
                              imageSize:imageSize, records:records, page:nil, inkCRC:nil, sheets:sheets,
                              inkChecks:sheets.map { Pack.crc32($0.content.ink) },
                              active:active, nextPage:nextPage, faces:faces, labelFontSlot:labelFontSlot, flashReservations:flashReservations.isEmpty ? nil : flashReservations, homeDelay:homeDelay == 0 ? nil : homeDelay, eventTargets:eventTargets.isEmpty ? nil : eventTargets, movie:movie.isEmpty ? nil : movie)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(archive)
    }

    public init(data: Data) throws {
        self.init()
        let archive = try PropertyListDecoder().decode(Archive.self, from:data)
        guard (1...16).contains(archive.version) else { throw ProjectError.version }
        guard (8...64).contains(archive.glyphSize), (16...480).contains(archive.imageSize),
              archive.format == "自动" || PixelFormat.allCases.contains(where: { $0.label == archive.format })
        else { throw ProjectError.invalid }
        if archive.version >= 3 {
            guard let fonts = archive.faces, fonts.count <= 512, Set(fonts).count == fonts.count,
                  fonts.allSatisfy({ !$0.name.isEmpty && (8...64).contains($0.size) })
            else { throw ProjectError.invalid }
            faces = fonts
        }
        for r in archive.records {
            guard !changed.contains(r.id), (1...1024).contains(r.width), (1...1024).contains(r.height),
                  r.rgba.count == r.width * r.height * 4, Pack.crc32(r.rgba) == r.crc,
                  let raster = Raster(width:r.width, height:r.height, rgba:Array(r.rgba))
            else { throw ProjectError.invalid }
            try put(Asset(id:r.id, name:r.name, category:r.category, kind:r.kind,
                          raster:raster, advance:r.advance))
        }
        if archive.version == 2 {
            guard let saved = archive.page, !saved.layers.contains(where: { $0.text != nil || $0.control != nil }), archive.inkCRC == Pack.crc32(saved.ink)
            else { throw ProjectError.invalid }
            try saved.validate(assets:assets)
            page = saved
        }
        if archive.version >= 3 {
            guard let list = archive.sheets, (1...32).contains(list.count),
                  let checks = archive.inkChecks, checks.count == list.count,
                  let cursor = archive.active, list.contains(where:{ $0.id == cursor }),
                  let next = archive.nextPage, next <= 0x04000000,
                  Set(list.map(\.id)).count == list.count else { throw ProjectError.invalid }
            for (sheet,check) in zip(list,checks) {
                guard sheet.id >= StudioPage.pageID, sheet.id < next, sheet.title.count <= 64,
                      check == Pack.crc32(sheet.content.ink) else { throw ProjectError.invalid }
                guard archive.version >= 14 || !sheet.content.usesCustomTheme else { throw ProjectError.invalid }
                guard archive.version >= 13 || !sheet.content.layers.contains(where: { $0.control?.profile != nil }) else { throw ProjectError.invalid }
                guard archive.version >= 10 || !sheet.content.layers.contains(where: { $0.control?.boardKey != nil }) else { throw ProjectError.invalid }
                guard archive.version >= 9 || !sheet.content.layers.contains(where: { $0.control != nil }) else { throw ProjectError.invalid }
                guard archive.version >= 8 || !sheet.content.layers.contains(where: { $0.text != nil }) else { throw ProjectError.invalid }
                guard archive.version >= 7 || !sheet.content.layers.contains(where: { $0.shape != nil }) else { throw ProjectError.invalid }
                try sheet.content.validate(assets:assets)
            }
            guard Self.validLinks(list), list.allSatisfy({ $0.content.display == list[0].content.display }),
                  archive.version >= 6 || list[0].content.display == .smartLock else { throw ProjectError.invalid }
            sheets = list
            active = cursor
            nextPage = next
        }
        if archive.version == 16 {
            guard let saved = archive.flashReservations, !saved.isEmpty else { throw ProjectError.invalid }
            try setFlashReservations(saved)
        } else if archive.flashReservations != nil {
            throw ProjectError.invalid
        }
        if let slot = archive.labelFontSlot {
            guard archive.version >= 15, selectLabelFont(slot) else { throw ProjectError.invalid }
        }
        if let seconds = archive.homeDelay {
            guard archive.version >= 12, setHomeDelay(seconds) else { throw ProjectError.invalid }
        }
        if let targets = archive.eventTargets {
            let names = Set(BoardEvent.allCases.map(\.symbol))
            let ids = Set(sheets.map(\.id))
            guard archive.version >= 11, targets.allSatisfy({ names.contains($0.key) && ids.contains($0.value) })
            else { throw ProjectError.invalid }
            eventTargets = targets
        }
        if archive.version == 4 || (archive.version >= 5 && archive.movie != nil) {
            guard let frames = archive.movie else { throw ProjectError.invalid }
            try AnimationCompiler.validate(frames)
            movie = frames
        }
        selected = Set(archive.selected)
        guard selected.isSubset(of:Set(assets.map(\.id))) else { throw ProjectError.invalid }
        format = archive.format
        baseHex = archive.baseHex
        fontName = archive.fontName
        glyphSize = archive.glyphSize
        chars = archive.chars
        imageSize = archive.imageSize
    }
}

public extension StudioProject {
    struct FaceIndex: Codable {
        public let slot: Int
        public let name: String
        public let size: Int
        public let glyphCount: Int
    }

    func fontIndex(for manifest:PackManifest) -> [FaceIndex] {
        let variants = manifest.entries.filter {
            $0.kind == ResourceKind.glyph.rawValue && (0x40000000..<0x80000000).contains($0.id)
        }
        let groups = Dictionary(grouping:variants, by:{ Int(($0.id >> 21) & 511) })
        return faces.enumerated().compactMap { slot,face in
            guard let entries = groups[slot] else { return nil }
            return FaceIndex(slot:slot,name:face.name,size:face.size,glyphCount:entries.count)
        }
    }
}
