import SwiftUI
import UIResourceCore

struct ShapeInspector: View {
    @Binding var style: UIResourceCore.ShapeStyle
    var existingLayer = true
    var colors = StudioPage.colors

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(style.kind.rawValue).font(.headline)
            colorPicker("描边", selection: $style.outline, allowClear: style.kind.closed && style.fill != 0)
            if style.kind.closed {
                colorPicker("填充", selection: $style.fill, allowClear: style.outline != 0)
            }
            if style.kind.closed && style.fill != 0 {
                colorPicker("渐变终点", selection: $style.gradientEnd, allowClear: true)
                if style.gradientEnd != 0 {
                    Toggle("垂直渐变",isOn:$style.vertical)
                    Button("反转渐变") { reverseStyle() }
                }
            }
            if existingLayer && style.kind == .arrow {
                Button("反转箭头") { reverseStyle() }
            }
            if style.kind == .polygon {
                Stepper("边数 \(style.sides)", value:$style.sides, in:3...12)
            }
            if style.outline != 0 {
                Stepper("线宽 \(style.thickness) px", value: $style.thickness, in: 1...15)
            }
            if style.kind == .rounded {
                Stepper("圆角 \(style.radius) px", value: $style.radius, in: 0...160)
            }
        }.controlSize(.small)
    }

    private func reverseStyle() {
        var next = style
        next.reverseDirection()
        style = next
    }

    private func colorPicker(_ label: String, selection: Binding<Int>, allowClear: Bool) -> some View {
        let names = ["无","白","黑","蓝","绿","红","灰","金","深蓝","青"].enumerated().map { i, name in
            colors[i] == StudioPage.colors[i] ? name : String(format:"0x%04X",colors[i].rgb565)
        }
        return VStack(alignment:.leading,spacing:3) {
            Text(label + " · " + names[selection.wrappedValue]).font(.caption)
            HStack(spacing:4) {
                ForEach(0..<10,id:\.self) { i in
                    let color = colors[i]
                    Button { selection.wrappedValue = i } label: {
                        Circle().fill(Color(red: Double(color.r)/255, green: Double(color.g)/255,
                                            blue: Double(color.b)/255, opacity: i == 0 ? 0 : 1))
                            .overlay { if i == 0 { Image(systemName:"nosign").font(.caption) } }
                            .overlay(Circle().stroke(selection.wrappedValue == i ? Color.accentColor : .secondary,
                                                     lineWidth: selection.wrappedValue == i ? 3 : 0.5))
                            .frame(width:17,height:17)
                    }.buttonStyle(.plain).disabled(i == 0 && !allowClear)
                        .accessibilityLabel(label + names[i]).help(names[i])
                }
            }
        }
    }
}
