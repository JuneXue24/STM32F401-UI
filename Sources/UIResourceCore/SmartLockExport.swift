import Foundation

public struct SmartLockKey: Encodable {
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
        let keys = Array("1234567890*#")
        return sheets.flatMap { sheet -> [SmartLockKey] in
            let entries = groups[sheet.id] ?? []
            let keypad = entries.first(where:{ $0.kind == "keypad" })
            return entries.enumerated().map { index,entry in
                let key: String?
                if let keypad {
                    key = entry.action == keypad.action ? "keypad" : nil
                } else {
                    key = index < keys.count ? String(keys[index]) : nil
                }
                return SmartLockKey(binding:entry,key:key)
            }
        }
    }

    func writeSmartLock(to root: URL) throws {
        guard display == .smartLock else { return }
        let folder = root.appendingPathComponent("SmartLock",isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false)
        let keys = smartLockKeys
        let bin = try Data(contentsOf:root.appendingPathComponent("ui_assets.bin"),options:.mappedIfSafe)
        guard bin.count >= 32 else { throw ProjectError.invalid }
        var code = String(format:"#define SL_EXPECTED_CRC 0x%08Xu\n",bin.r32(24))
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
        try Self.copyFirmware(["ui_smartlock.c","ui_smartlock.h","ui_smartlock_task.c","SmartLock.md"],to:folder)
    }
}
