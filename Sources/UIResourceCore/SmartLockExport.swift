import Foundation

public struct SmartLockKey: Encodable {
    public static let buttons = "1234567890*#".map(String.init)
    public let binding: ActionBinding
    public let key: String?
    public var description: String {
        guard let key else { return "未分配" }
        return key == "keypad" ? "0–9 · * 删除 · # 确认" : "按键 " + key
    }
}

public extension StudioProject {
    var smartLockKeys: [SmartLockKey] {
        guard display == .smartLock else { return [] }
        let groups = Dictionary(grouping:actionBindings,by:\.page)
        return sheets.flatMap { sheet -> [SmartLockKey] in
            let entries = groups[sheet.id] ?? []
            let keypad = entries.first(where:{ $0.kind == "keypad" })
            func preference(_ entry: ActionBinding) -> String? {
                sheet.content.layers[entry.slot-1].control?.boardKey
            }
            let reserved = Set(entries.compactMap(preference))
            var available = Self.availableKeys(excluding:reserved)
            var used = Set<String>()
            return entries.map { entry in
                let key: String?
                if let keypad {
                    key = entry.action == keypad.action ? "keypad" : nil
                } else if let fixed = preference(entry) {
                    key = SmartLockKey.buttons.contains(fixed) && used.insert(fixed).inserted ? fixed : nil
                } else {
                    key = available.next()
                }
                return SmartLockKey(binding:entry,key:key)
            }
        }
    }

    private static func availableKeys(excluding reserved: Set<String>) -> IndexingIterator<[String]> {
        SmartLockKey.buttons.filter { !reserved.contains($0) }.makeIterator()
    }

    func writeSmartLock(to root: URL) throws {
        guard display == .smartLock else { return }
        let folder = root.appendingPathComponent("SmartLock",isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false)
        let keys = smartLockKeys
        let bin = try Data(contentsOf:root.appendingPathComponent("ui_assets.bin"),options:.mappedIfSafe)
        guard bin.count >= 32 else { throw ProjectError.invalid }
        var code = String(format:"#define SL_EXPECTED_CRC 0x%08Xu\n",bin.r32(24))
        code += "#define SL_HOME_SAMPLES \(homeDelay * 100)u\n"
        code += "static const sl_map_t sl_map[] = {\n"
        for item in keys {
            guard let key = item.key else { continue }
            let value = key == "keypad" ? "0" : "'\(key)'"
            code += "    {\(item.binding.page)u,\(item.binding.symbol),\(value)},\n"
        }
        code += "    {0,0,0}\n};\n"
        try code.write(to:folder.appendingPathComponent("ui_smartlock_map.inc"),atomically:true,encoding:.utf8)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        try encoder.encode(keys).write(to:folder.appendingPathComponent("keys.json"))
        try encoder.encode(boardFlow).write(to:folder.appendingPathComponent("routes.json"))
        try writeEvents(to:folder)
        try Self.copyFirmware(["ui_smartlock.c","ui_smartlock.h","ui_smartlock_task.c","SmartLock.md"],to:folder)
    }
}
