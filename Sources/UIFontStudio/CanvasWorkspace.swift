import SwiftUI
import AppKit
import UIResourceCore

private struct CanvasInput: NSViewRepresentable {
    var enabled: Bool
    var zoom: (CGPoint, CGFloat) -> Void
    var pan: (CGSize) -> Void

    func makeNSView(context: Context) -> Receiver { Receiver() }
    func updateNSView(_ view: Receiver, context: Context) { view.input = self }
    static func dismantleNSView(_ view: Receiver, coordinator: ()) { view.stop() }

    final class Receiver: NSView {
        var input: CanvasInput?
        private var monitor: Any?
        private var space = false
        private var drag: CGPoint?
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            drag = nil
            space = false
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching:
                [.scrollWheel, .keyDown, .keyUp, .leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
                    guard let self else { return event }
                    return self.consume(event) ? nil : event
                }
        }

        private func consume(_ event: NSEvent) -> Bool {
            guard let window, window.isKeyWindow, event.window === window,
                  let input, input.enabled, !isHiddenOrHasHiddenAncestor else {
                space = false
                drag = nil
                return false
            }
            if event.type == .keyUp && event.keyCode == 49 {
                defer { space = false }
                return space
            }
            if event.type == .leftMouseUp, drag != nil { drag = nil; return true }
            if event.type == .leftMouseDragged, let old = drag {
                let point = convert(event.locationInWindow, from:nil)
                input.pan(CGSize(width:point.x-old.x, height:point.y-old.y))
                drag = point
                return true
            }
            let point = convert(window.mouseLocationOutsideOfEventStream, from:nil)
            guard bounds.contains(point) else { return false }
            if event.type == .keyDown && event.keyCode == 49,
               !(window.firstResponder is NSTextView),
               event.modifierFlags.intersection([.command,.control,.option]).isEmpty {
                space = true
                return true
            }
            if event.type == .leftMouseDown && space {
                drag = point
                return true
            }
            guard event.type == .scrollWheel else { return false }
            if event.hasPreciseScrollingDeltas && !event.modifierFlags.contains(.command) {
                input.pan(CGSize(width:event.scrollingDeltaX,height:event.scrollingDeltaY))
            } else if event.scrollingDeltaY != 0 {
                let factor = event.hasPreciseScrollingDeltas ? 0.012 : 0.15
                input.zoom(point, exp(max(-0.5,min(0.5,event.scrollingDeltaY*factor))))
            }
            return true
        }
    }
}

struct CanvasWorkspace<Content: View>: View {
    let panel: UIResourceCore.Display
    @Binding var camera: CanvasCamera
    @Binding var guides: CanvasGuides
    let metrics: DragMetrics?
    let snapping: Bool
    let busy: Bool
    let content: Content
    @State private var cursor: CGPoint?
    @State private var pending: (vertical: Bool, pixel: Int)?
    @State private var autoFit = true
    private let ruler: CGFloat = 22

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Button("适应") { autoFit = true }.disabled(busy)
                Menu("\(Int((camera.zoom * 100).rounded()))%") {
                    ForEach([50,100,200,400,800,1600],id:\.self) { percent in
                        Button("\(percent)%") {
                            autoFit = false
                            camera = CanvasCamera()
                            camera.magnify(to: Double(percent)/100)
                        }
                    }
                }.frame(width: 82).disabled(busy)
                Spacer()
                Button("清除参考线") { guides = CanvasGuides() }
                    .disabled(busy || guides == CanvasGuides())
            }.controlSize(.small)
            GeometryReader { geo in
                let size = CGSize(width:max(1,geo.size.width-ruler),height:max(1,geo.size.height-ruler))
                let origin = CGPoint(x:(size.width-CGFloat(panel.width)*camera.zoom)/2+camera.panX,
                                     y:(size.height-CGFloat(panel.height)*camera.zoom)/2+camera.panY)
                ZStack(alignment:.topLeading) {
                    ZStack(alignment:.topLeading) {
                        Color.secondary.opacity(0.075)
                        content.fixedSize()
                            .frame(width:size.width,height:size.height,alignment:.topLeading)
                            .offset(x:origin.x,y:origin.y)
                        lines(origin)
                    }
                    .frame(width:size.width,height:size.height,alignment:.topLeading)
                    .contentShape(Rectangle()).clipped()
                    .background(CanvasInput(enabled:!busy && pending == nil, zoom: { point, factor in
                        autoFit = false
                        camera.magnify(to:camera.zoom*factor,x:point.x-size.width/2,y:point.y-size.height/2)
                        constrain(size)
                    }, pan: { delta in
                        autoFit = false
                        camera.pan(dx:delta.width,dy:delta.height,panel:panel,width:size.width,height:size.height)
                    }))
                    .onContinuousHover { phase in
                        if case let .active(point) = phase {
                            cursor = CGPoint(x:(point.x-origin.x)/camera.zoom,y:(point.y-origin.y)/camera.zoom)
                        } else { cursor = nil }
                    }
                    .offset(x:ruler,y:ruler)
                    strip(true,origin.x).frame(width:size.width,height:ruler).offset(x:ruler)
                    strip(false,origin.y).frame(width:ruler,height:size.height).offset(y:ruler)
                    Text("px").font(.caption2).foregroundStyle(.secondary).frame(width:ruler,height:ruler)
                }
                .frame(width:geo.size.width,height:geo.size.height,alignment:.topLeading)
                .clipped()
                .onAppear { fit(size) }
                .onChange(of:size) { _ in if autoFit { fit(size) } else { constrain(size) } }
                .onChange(of:autoFit) { value in if value { fit(size) } }
                .onChange(of:panel) { _ in autoFit = true; fit(size); pending = nil; cursor = nil }
            }
            status.font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private func fit(_ size: CGSize) { camera.fit(panel,width:size.width,height:size.height) }
    private func constrain(_ size: CGSize) { camera.pan(dx:0,dy:0,panel:panel,width:size.width,height:size.height) }

    @ViewBuilder private var status: some View {
        if let pending {
            Text("\(pending.vertical ? "X" : "Y") = \(pending.pixel) px · 松开标尺外添加，拖回取消")
        } else if let m = metrics {
            let gapX = m.horizontalGap.map(String.init) ?? "–"
            let gapY = m.verticalGap.map(String.init) ?? "–"
            Text("X \(m.left)  Y \(m.top)   \(m.width)×\(m.height)   ΔX \(m.dx)  ΔY \(m.dy)   间距 \(gapX) / \(gapY) px")
        } else if let cursor, cursor.x >= 0, cursor.y >= 0,
                  cursor.x < CGFloat(panel.width), cursor.y < CGFloat(panel.height) {
            Text("X \(Int(cursor.x))  Y \(Int(cursor.y)) px · 空格拖动平移")
        } else {
            Text("滚轮缩放 · 空格拖动平移 · 从标尺拖出参考线")
        }
    }

    private func strip(_ horizontal: Bool, _ start: CGFloat) -> some View {
        let extent = horizontal ? panel.width : panel.height
        return Canvas { context, size in
            let interval = camera.tickInterval
            for pixel in stride(from:0,through:extent,by:interval == 5 ? 1 : max(1,interval/2)) {
                let p = start + CGFloat(pixel)*camera.zoom
                let major = pixel % interval == 0
                var path = Path()
                let inset: CGFloat = major ? 6 : 3
                path.move(to: horizontal ? CGPoint(x:p,y:ruler-inset) : CGPoint(x:ruler-inset,y:p))
                path.addLine(to: horizontal ? CGPoint(x:p,y:ruler) : CGPoint(x:ruler,y:p))
                context.stroke(path,with:.color(.secondary),lineWidth:1)
                if major {
                    let label = Text("\(pixel)").font(.system(size:9,design:.monospaced))
                    context.draw(label,at:horizontal ? CGPoint(x:p,y:8) : CGPoint(x:9,y:p))
                }
            }
        }.background(Color(nsColor:.controlBackgroundColor)).clipped().contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance:1).onChanged { v in
            let pos = horizontal ? v.location.x : v.location.y
            pending = (horizontal, min(extent,max(0,Int(((pos-start)/camera.zoom).rounded()))))
        }.onEnded { v in
            defer { pending = nil }
            if let pending, (horizontal ? v.location.y : v.location.x) > ruler {
                guides.place(pending.pixel,vertical:horizontal,panel:panel)
            }
        })
    }

    private func lines(_ origin: CGPoint) -> some View {
        Canvas { context, size in
            func draw(_ pixel: Int, _ vertical: Bool, _ color: Color) {
                let position = (vertical ? origin.x : origin.y) + CGFloat(pixel)*camera.zoom
                var path = Path()
                path.move(to:vertical ? CGPoint(x:position,y:0) : CGPoint(x:0,y:position))
                path.addLine(to:vertical ? CGPoint(x:position,y:size.height) : CGPoint(x:size.width,y:position))
                context.stroke(path,with:.color(color),lineWidth:1)
            }
            for x in guides.x { draw(x,true,.cyan) }
            for y in guides.y { draw(y,false,.cyan) }
            if let pending { draw(pending.pixel,pending.vertical,.orange) }
            if let m = metrics, snapping {
                for x in m.lines.x { draw(x,true,.pink) }
                for y in m.lines.y { draw(y,false,.pink) }
            }
        }.allowsHitTesting(false)
    }
}
