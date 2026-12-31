#if os(macOS)
import SwiftUI
import UIResourceCore

struct CanvasTools: View {
    @Binding var mode: Int
    @Binding var shape: UIResourceCore.ShapeStyle
    let ink: Int

    private func tool(_ id:Int, _ name:String, _ icon:String) -> some View {
        Button { mode = id } label: {
            Image(systemName:icon).font(.system(size:14,weight:.medium))
                .frame(width:34,height:30).contentShape(Rectangle())
                .foregroundStyle(mode == id ? Color.white : Color.primary)
                .background(mode == id ? Color.pink : Color.clear,in:RoundedRectangle(cornerRadius:8))
        }.buttonStyle(.plain).help(name).accessibilityLabel(name)
            .accessibilityAddTraits(mode == id ? .isSelected : [])
    }

    var body: some View {
        HStack(spacing:3) {
            tool(0,"移动","cursorarrow")
            tool(3,"框选","rectangle.dashed")
            Divider().frame(height:18)
            tool(1,"画笔","pencil.tip")
            tool(2,"橡皮","eraser")
            tool(5,"油漆桶","drop.fill")
            tool(6,"吸管","eyedropper")
            Divider().frame(height:18)
            tool(7,"文字","textformat")
            Menu {
                ForEach(ShapeKind.allCases,id:\.self) { kind in
                    Button(kind.rawValue) {
                        if !kind.closed && shape.outline == 0 { shape.outline = ink }
                        shape.kind = kind
                        mode = 4
                    }
                }
            } label: {
                Label(mode == 4 ? shape.kind.rawValue : "图形",systemImage:"square.on.circle")
            }.menuStyle(.borderlessButton).frame(width:86)
                .foregroundStyle(mode == 4 ? Color.pink : Color.primary)
        }.padding(5)
            .background { Color.clear.studioSurface().allowsHitTesting(false) }
            .overlay(RoundedRectangle(cornerRadius:12).stroke(Color.primary.opacity(0.12)).allowsHitTesting(false))
    }
}
#endif
