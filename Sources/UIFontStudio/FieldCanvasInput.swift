#if os(macOS)
import SwiftUI
import AppKit
import UIResourceCore

struct FieldCanvasInput: NSViewRepresentable {
    let begin: (CGPoint) -> Bool
    let move: (CGSize, Bool) -> Void
    let cancel: () -> Void
    let nudge: (Int, Int) -> Void

    func makeNSView(context: Context) -> Receiver { Receiver() }
    func updateNSView(_ view: Receiver, context: Context) { view.input = self }

    final class Receiver: NSView {
        var input: FieldCanvasInput?
        private var origin: CGPoint?
        override var isFlipped: Bool { true }
        override var acceptsFirstResponder: Bool { true }

        override func mouseDown(with event: NSEvent) {
            window?.makeFirstResponder(self)
            let point = convert(event.locationInWindow,from:nil)
            origin = input?.begin(point) == true ? point : nil
        }

        private func translate(_ event: NSEvent, ending: Bool) {
            guard let origin else { return }
            let point = convert(event.locationInWindow,from:nil)
            if ending { self.origin = nil }
            input?.move(CGSize(width:point.x-origin.x,height:point.y-origin.y),ending)
        }

        override func mouseDragged(with event: NSEvent) { translate(event,ending:false) }
        override func mouseUp(with event: NSEvent) { translate(event,ending:true) }

        override func cancelOperation(_ sender: Any?) {
            guard origin != nil else { return }
            origin = nil
            input?.cancel()
        }

        override func resignFirstResponder() -> Bool {
            cancelOperation(nil)
            return super.resignFirstResponder()
        }

        override func keyDown(with event: NSEvent) {
            if event.keyCode == 53 { cancelOperation(nil); return }
            guard event.modifierFlags.intersection([.command,.option,.control]).isEmpty else {
                super.keyDown(with:event)
                return
            }
            let step = event.modifierFlags.contains(.shift) ? 10 : 1
            switch event.keyCode {
            case 123: input?.nudge(-step,0)
            case 124: input?.nudge(step,0)
            case 125: input?.nudge(0,step)
            case 126: input?.nudge(0,-step)
            default: super.keyDown(with:event)
            }
        }
    }
}

struct FieldAlignmentTools: View {
    @Binding var page: StudioPage
    let slot: Int
    @State private var reference: Int?
    private let icons = ["align.horizontal.left","align.horizontal.center","align.horizontal.right",
                         "align.vertical.top","align.vertical.center","align.vertical.bottom"]

    var body: some View {
        let peers = page.fields.indices.filter { $0 != slot && page.fields[$0].enabled }
        let target = reference.flatMap { peers.contains($0) ? $0 : nil }
        VStack(alignment:.leading,spacing:6) {
            Picker("对齐参照",selection:Binding(get:{ target },set:{ reference = $0 })) {
                Text("屏幕").tag(Int?.none)
                ForEach(peers,id:\.self) { i in Text(LiveField.titles[i]).tag(Optional(i)) }
            }
            HStack(spacing:5) {
                ForEach(LayerPlacement.allCases.indices,id:\.self) { i in
                    let edge = LayerPlacement.allCases[i]
                    let next = page.aligningField(slot,to:edge,reference:target)
                    Button { if let next { page = next } } label: {
                        Image(systemName:icons[i]).frame(width:19,height:16)
                    }.help(edge.rawValue).accessibilityLabel(edge.rawValue).disabled(next == nil)
                }
            }
        }.controlSize(.small)
    }
}
#endif
