import Foundation

/// Physical payload attribution, excluding the header and per-entry index.
public struct FlashResource: Identifiable, Sendable, Encodable {
    public let id: UInt32
    public let entry: PackEntry
    public let group: String
    public let rawAddress, compressedAddress, rawBytes, storedBytes: Int
    public let codec: String

    // The corresponding entry is already included in FlashReport.entries.
    private enum CodingKeys: String, CodingKey {
        case id, group, rawAddress, compressedAddress, rawBytes, storedBytes, codec
    }

    init(entry:PackEntry, group:String, base:Int, rawOffset:Int) {
        self.entry = entry
        id = entry.id
        self.group = group
        rawAddress = base + rawOffset
        compressedAddress = base + Int(entry.offset)
        rawBytes = (Int(entry.stride) * Int(entry.height) + 3) & ~3
        storedBytes = entry.sharedWith == nil ? (Int(entry.length) + 3) & ~3 : 0
        switch entry.codec ?? 0 {
        case 0: codec = "RAW"
        case 1: codec = "RLE"
        case 2: codec = "IDX4"
        case 3: codec = "IDX8"
        case 4: codec = "ALPHA2"
        case 5: codec = "ALPHA4"
        default: codec = "未知"
        }
    }

    public var idHex: String { String(format:"0x%08X",id) }
    public var savedBytes: Int { rawBytes - storedBytes }

    public func address(compact:Bool) -> String {
        String(format:"0x%06X",compact ? compressedAddress : rawAddress)
    }
}

public enum FlashOrder: String, CaseIterable {
    case stored = "UIF2 占用"
    case original = "UIF1 占用"
    case savings = "节省空间"

    func weight(_ item:FlashResource) -> Int {
        switch self {
        case .stored: return item.storedBytes
        case .original: return item.rawBytes
        case .savings: return item.savedBytes
        }
    }
}

public extension FlashReport {
    func ranked(group:String = "", query:String = "", order:FlashOrder = .stored) -> [FlashResource] {
        let key = query.trimmingCharacters(in:.whitespacesAndNewlines)
        return resources.filter { item in
            guard group.isEmpty || item.group == group else { return false }
            return key.isEmpty || item.entry.name.localizedCaseInsensitiveContains(key)
                || item.idHex.localizedCaseInsensitiveContains(key)
                || item.entry.category.localizedCaseInsensitiveContains(key)
                || item.codec.localizedCaseInsensitiveContains(key)
        }.sorted { a,b in
            let x = order.weight(a), y = order.weight(b)
            return x == y ? a.id < b.id : x > y
        }
    }
}
