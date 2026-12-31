#if os(macOS)
import SwiftUI
import AppKit
import UIResourceCore

struct RGBThemeEditor: View {
    @Binding var options: ThemeOptions
    @State private var role = 2
    @State private var hex = ""
    @State private var previous: ThemeOptions?

    private var word: UInt16 {
        let p = options.palette
        return [p.background,p.foreground,p.accent][role]
    }

    private func update(_ value: UInt16) {
        var palette = options.palette
        switch role {
        case 0: palette.background = value
        case 1: palette.foreground = value
        default: palette.accent = value
        }
        previous = nil
        options.custom = palette
        hex = ""
    }

    private func well(_ title: String, _ value: UInt16, _ index: Int) -> some View {
        let c = RGBA(rgb565:value)
        return Button {
            role = index
            hex = ""
        } label: {
            VStack(spacing:4) {
                RoundedRectangle(cornerRadius:8)
                    .fill(Color(.sRGB,red:Double(c.r)/255,green:Double(c.g)/255,blue:Double(c.b)/255))
                    .frame(height:34)
                    .overlay(RoundedRectangle(cornerRadius:8).stroke(role == index ? Color.pink : .secondary,lineWidth:role == index ? 2 : 0.5))
                Text(title).font(.caption)
                Text(String(format:"%04X",value)).font(.caption.monospaced())
            }
        }.buttonStyle(.plain)
    }

    private func component(_ name: String, shift: Int, mask: UInt16) -> some View {
        let value = (word >> shift) & mask
        let binding = Binding<Double>(get:{ Double(value) },set:{ next in
            update((word & ~(mask << shift)) | (UInt16(next.rounded()) << shift))
        })
        return HStack {
            Text(name).font(.caption.bold()).frame(width:16)
            Slider(value:binding,in:0...Double(mask),step:1)
            Text("\(value)").monospacedDigit().frame(width:22)
        }
    }

    private var parsed: UInt16? {
        let code = hex.trimmingCharacters(in:.whitespacesAndNewlines).uppercased()
        let digits = code.hasPrefix("0X") ? String(code.dropFirst(2)) : code
        guard digits.count == 4, digits.allSatisfy(\.isHexDigit) else { return nil }
        return UInt16(digits,radix:16)
    }

    var body: some View {
        let palette = options.palette
        HStack {
            well("背景",palette.background,0)
            well("文字",palette.foreground,1)
            well("强调",palette.accent,2)
        }
        component("R",shift:11,mask:31)
        component("G",shift:5,mask:63)
        component("B",shift:0,mask:31)
        HStack {
            TextField(String(format:"0x%04X",word),text:$hex)
                .font(.body.monospaced()).onSubmit { if let parsed { update(parsed) } }
            Button("设色") { if let parsed { update(parsed) } }.disabled(parsed == nil)
        }
        Text("输入四位十六进制数，按回车设色。").font(.caption).foregroundStyle(.secondary)
        Divider()
        HStack {
            Text("文字 / 背景")
            Spacer()
            Text(String(format:"%.2f : 1",palette.textContrast)).monospacedDigit()
                .foregroundStyle(palette.textContrast < RGBTheme.minimumTextContrast ? Color.orange : .secondary)
        }
        HStack {
            Text("强调 / 背景")
            Spacer()
            Text(String(format:"%.2f : 1",palette.accentContrast)).monospacedDigit()
                .foregroundStyle(palette.accentContrast < RGBTheme.minimumAccentContrast ? Color.orange : .secondary)
        }
        if let saved = previous {
            Button("撤回配色调整",systemImage:"arrow.uturn.backward") {
                options.custom = saved.custom
                previous = nil
                hex = ""
            }
        } else {
            Button("改善对比度",systemImage:"wand.and.stars") {
                previous = options
                options.custom = palette.corrected()
                hex = ""
            }.disabled(!palette.needsCorrection)
                .help("保留背景，只调整未达标的文字和强调色。目标分别为 4.5∶1 和 3∶1。")
        }
    }
}
#endif
