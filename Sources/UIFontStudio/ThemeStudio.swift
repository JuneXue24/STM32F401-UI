#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import UIResourceCore

struct ThemeStudio: View {
    @Binding var project: StudioProject
    @Environment(\.dismiss) private var dismiss
    @State private var options = ThemeOptions(.amber)
    @State private var allPages = true
    @State private var original = false

    @State private var customTab = false
    @State private var importID = UUID()
    @State private var failure = ""

    init(project: Binding<StudioProject>) {
        _project = project
        if let saved = project.wrappedValue.page.themeOptions {
            _options = State(initialValue:saved)
            _customTab = State(initialValue:true)
        }
    }

    private func loadTheme() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let file = try FileHandle(forReadingFrom:url)
            defer { try? file.close() }
            let decoded = try ThemeOptions(themeData:file.read(upToCount:16385) ?? Data())
            importID = UUID()
            options = decoded
            customTab = decoded.custom != nil
            original = false
        } catch { failure = "无法读取主题，请选择有效的主题 JSON 文件。" }
    }

    private func saveTheme() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "SmartHome-Theme.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try options.themeData().write(to:url,options:.atomic) }
        catch { failure = error.localizedDescription }
    }

    private func swatch(_ index: Int) -> Color {
        let c = StudioPage.colors[index]
        return Color(red:Double(c.r)/255,green:Double(c.g)/255,blue:Double(c.b)/255)
    }

    private func preset(_ theme: StudioTheme) -> some View {
        let chosen = options.custom == nil && theme == options.theme
        return Button {
            options.custom = nil
            options.theme = theme
            options.profile = theme.profile
            original = false
        } label: {
            HStack(spacing:10) {
                ZStack {
                    RoundedRectangle(cornerRadius:8).fill(swatch(theme.background))
                    Capsule().fill(swatch(theme.accent)).frame(width:24,height:9)
                }.frame(width:42,height:30)
                Text(theme.rawValue).fontWeight(chosen ? .bold : .regular)
                Spacer()
                if chosen { Image(systemName:"checkmark.circle.fill").foregroundStyle(.pink) }
            }.padding(7).background(chosen ? Color.pink.opacity(0.12) : .clear,in:RoundedRectangle(cornerRadius:12))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private var controls: some View {
        VStack(alignment:.leading,spacing:9) {
            Picker("配色",selection:$customTab) {
                Text("预设").tag(false)
                Text("RGB565").tag(true)
            }.labelsHidden().pickerStyle(.segmented)
            if customTab {
                RGBThemeEditor(options:$options).id(importID)
            } else {
                VStack(spacing:1) {
                ForEach(StudioTheme.allCases,id:\.self) { preset($0) }
                }
            }
            Divider()
            Text("按键外形").font(.headline)
            Picker("按键外形",selection:$options.profile) {
                ForEach(ButtonProfile.allCases,id:\.self) { Text($0.rawValue).tag($0) }
            }.labelsHidden().pickerStyle(.segmented)
            Toggle("图标着色",isOn:$options.tintIcons)
            Toggle("调整几何图形",isOn:$options.includeShapes)
            Toggle("保留图形与进度条红绿色",isOn:$options.preserveStatus)
            Spacer()
            Text("跳过隐藏和锁定图层。手绘、照片和原始素材保持不变。")
                .fixedSize(horizontal:false,vertical:true).font(.caption).foregroundStyle(.secondary)
        }.frame(width:210)
    }

    private func tile(_ sheet: StudioProject.Sheet, assets: [Asset], size: CGFloat) -> some View {
        let panel = sheet.content.display
        let scale = size / CGFloat(max(panel.width,panel.height))
        let result = try? sheet.content.preview(assets,values:project.previewValues(),checkContrast:true)
        let warnings = result?.warnings ?? []
        return VStack(spacing:6) {
            if let render = result {
                Thumb(raster:render.image)
                    .frame(width:CGFloat(panel.width)*scale,height:CGFloat(panel.height)*scale)
                    .clipShape(RoundedRectangle(cornerRadius:9))
                    .overlay(RoundedRectangle(cornerRadius:9).stroke(.secondary.opacity(0.25)))
            } else {
                Text("预览失败").foregroundStyle(.orange).frame(width:size,height:size)
            }
            HStack(spacing:4) {
                if !warnings.isEmpty {
                    Image(systemName:"exclamationmark.triangle.fill").foregroundStyle(.orange)
                        .accessibilityLabel(warnings.joined(separator:"，"))
                }
                Text(sheet.title).font(.callout).lineLimit(1)
            }.help(([sheet.title] + warnings).joined(separator:"\n"))
        }.frame(width:size)
    }

    var body: some View {
        let preview = project.themed(options,allPages:allPages)
        let pages = (original ? project : preview).sheets.filter { allPages || $0.id == project.active }
        let single = pages.count == 1
        VStack(spacing:14) {
            HStack {
                Text("界面主题").font(.title2.bold())
                Picker("范围",selection:$allPages) {
                    Text("当前页").tag(false)
                    Text("全部 \(project.sheets.count) 页").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width:178)
                Spacer()
                Button("导入",action:loadTheme)
                Button("保存主题",action:saveTheme)
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("应用到 \(pages.count) 页") { project = preview; dismiss() }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
            HStack(spacing:18) {
                controls
                Divider()
                VStack(spacing:12) {
                    HStack {
                        Text(original ? "原始外观" : (options.custom == nil ? options.theme.rawValue : "自定义")).bold()
                        Text(project.display.label).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        if !original && options.palette.needsCorrection {
                            Label("对比度偏低",systemImage:"exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                        }
                        Spacer()
                        Toggle("对比原图",isOn:$original).toggleStyle(.switch).controlSize(.small)
                    }
                    ScrollView {
                        LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:single ? 1 : 3),spacing:16) {
                            ForEach(pages) { sheet in
                                tile(sheet,assets:project.assets,size:single ? 360 : ((7...9).contains(pages.count) ? 122 : 158))
                            }
                        }.padding(.vertical,5)
                    }
                }
            }
            Text("将指针停在带警告的页名上查看动态字段问题。导出后请同步更新 BIN 和 C 文件。")
                .font(.caption).foregroundStyle(.secondary)
        }.padding(20).frame(width:852,height:648)
            .alert("主题文件",isPresented:Binding(get:{ !failure.isEmpty },set:{ if !$0 { failure = "" } })) {
                Button("好") { failure = "" }
            } message: { Text(failure) }
            .onChange(of:options) { original = false }
    }
}
#endif
