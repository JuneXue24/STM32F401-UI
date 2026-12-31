import Foundation

public struct ActionBinding: Encodable, Sendable {
    public let page: UInt32
    public let slot: Int
    public let action: Int
    public let symbol: String
    public let kind: String
    public let label: String
    public let target: UInt32?
    public let x, y, width, height: Int
}

public extension StudioProject {
    var actionBindings: [ActionBinding] {
        // Sort by stable page ID, independent of the scene navigation order.
        sheets.sorted { $0.id < $1.id }.enumerated().flatMap { number,sheet in
            sheet.content.layers.enumerated().compactMap { index,layer -> ActionBinding? in
                guard layer.visible, let c = layer.control, c.kind == .button || c.kind == .keypad else { return nil }
                return ActionBinding(page:sheet.id,slot:index+1,action:number*64+index+1,
                                     symbol:String(format:"UI_ACTION_%08X_%02d",sheet.id,index+1),
                                     kind:c.kind == .button ? "button" : "keypad",
                                     label:layer.label ?? (c.kind == .button ? c.caption : "OK"),target:c.target,
                                     x:layer.x,y:layer.y,width:layer.width,height:layer.height)
            }
        }
    }

    func writeActions(to folder: URL) throws {
        let bindings = actionBindings
        var header = "#ifndef UI_BINDINGS_H\n#define UI_BINDINGS_H\n#include \"ui_actions.h\"\n"
        var code = """
        #include "ui_bindings.h"
        typedef struct { uint32_t page,target; uint16_t action; uint8_t keypad; } action_t;
        typedef struct { uint32_t page; int16_t x,y; uint16_t w,h,color; } pin_t;
        static const action_t actions[] = {

        """
        for b in bindings {
            guard b.target == nil || sheets.contains(where:{ $0.id == b.target }) else { throw ProjectError.invalid }
            header += "#define \(b.symbol) \(b.action)u\n"
            code += "    {\(b.page)u,\(b.target ?? 0)u,\(b.action)u,\(b.kind == "keypad" ? 1 : 0)u},\n"
        }
        code += "    {0,0,0,0}\n};\nstatic const pin_t pins[] = {\n"
        for sheet in sheets {
            try sheet.content.validate(assets:assets)
            for layer in sheet.content.layers where layer.visible && layer.control?.kind == .pin {
                guard let c = layer.control else { continue }
                let color = StudioPage.colors[c.accent]
                let rgb = (Int(color.r >> 3) << 11) | (Int(color.g >> 2) << 5) | Int(color.b >> 3)
                code += "    {\(sheet.id)u,\(layer.x),\(layer.y),\(layer.width),\(layer.height),\(rgb)u},\n"
            }
        }
        code += "    {0,0,0,0,0,0}\n};\n#include \"ui_actions_impl.inc\"\n"
        header += "#endif\n"
        try code.write(to:folder.appendingPathComponent("ui_actions.c"),atomically:true,encoding:.utf8)
        try header.write(to:folder.appendingPathComponent("ui_bindings.h"),atomically:true,encoding:.utf8)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        try encoder.encode(bindings).write(to:folder.appendingPathComponent("ui_actions.json"))
    }
}
