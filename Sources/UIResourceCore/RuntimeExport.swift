import Foundation
import UICompiler

public struct LiveField: Codable, Sendable {
    public var enabled = false
    public var x,y,width,height: Int
    public var color = 1
    public static let titles = ["时间","电量","密码位数","动态文本"]
    public static let defaults = [
        LiveField(x:78,y:10,width:60,height:14),
        LiveField(x:178,y:10,width:48,height:14),
        LiveField(x:48,y:185,width:144,height:14),
        LiveField(x:12,y:210,width:216,height:24)
    ]
    public var valid: Bool { fits(.smartLock) }
    public func fits(_ panel: Display) -> Bool {
        (1...panel.width).contains(width) && (1...panel.height).contains(height) &&
        (0...(panel.width-width)).contains(x) && (0...(panel.height-height)).contains(y) &&
        (1..<StudioPage.colors.count).contains(color)
    }
    func words(_ palette: [RGBA]) -> [UInt32] {
        guard enabled else { return [0,0,0,0,0] }
        let c = palette[color]
        let rgb = (UInt32(c.r)>>3)<<11 | (UInt32(c.g)>>2)<<5 | (UInt32(c.b)>>3)
        return [UInt32(x),UInt32(y),UInt32(width),UInt32(height),rgb]
    }
}

public extension StudioProject {
    func pageCode(header:Bool) throws -> Data {
        var values = [UInt32]()
        for sheet in sheets {
            try sheet.content.validate(assets:assets)
            values.append(sheet.id)
            for field in sheet.content.fields { values += field.words(sheet.content.palette) }
        }
        var bytes = [CChar](repeating:0,count:16384)
        let length = uif_pages(values,UInt32(sheets.count),&bytes,16384,header ? 1 : 0)
        guard length > 0 else { throw ProjectError.invalid }
        let data = Data(bytes.prefix(Int(length)).map { UInt8(bitPattern:$0) })
        if header, let slot = labelFontSlot {
            let source = String(decoding:data,as:UTF8.self)
            guard let end = source.range(of:"#endif",options:.backwards) else { throw ProjectError.invalid }
            return Data((source[..<end.lowerBound] + "#define UI_LABEL_FONT_SLOT \(slot)u\n" + source[end.lowerBound...]).utf8)
        }
        return data
    }

    func exportRuntime(to target:URL, values: PreviewValues = PreviewValues()) throws -> PackManifest {
        guard let base = UInt32(baseHex,radix:16), partition > 0 else { throw ProjectError.invalid }
        let fm = FileManager.default
        guard !fm.fileExists(atPath:target.path) else { throw CocoaError(.fileWriteFileExists) }
        let temp = target.deletingLastPathComponent().appendingPathComponent(".tmp-"+UUID().uuidString)
        try fm.createDirectory(at:temp,withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:temp) }
        let items = try pageAssets(compact:true) + assets.filter { $0.kind == .glyph }
        let report = try Pack.export(items,to:temp,capacity:partition,baseAddress:base,compact:true)
        try display.header.write(to:temp.appendingPathComponent("ui_display.h"),atomically:true,encoding:.utf8)
        try pageCode(header:true).write(to:temp.appendingPathComponent("ui_pages.h"))
        try pageCode(header:false).write(to:temp.appendingPathComponent("ui_pages.c"))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        try encoder.encode(fontIndex(for:report)).write(to:temp.appendingPathComponent("ui_fonts.json"))
        try auditFields(values:values).reportData().write(to:temp.appendingPathComponent("ui_field_audit.json"))
        try writeActions(to:temp)
        try writeSmartLock(to:temp)
        try Self.copyFirmware(["Actions.md","ui_actions.h","ui_actions_impl.inc","ui_runtime.h","ui_runtime.c","ui_pack.h","ui_pack.c",
                               "ui_task.example.c","ui_task.example.h","link_receiver.c","link_receiver.h",
                               "link_wire.h","link_port.example.c","DeviceLink.md"],to:temp)
        try fm.moveItem(at:temp,to:target)
        return report
    }
}
