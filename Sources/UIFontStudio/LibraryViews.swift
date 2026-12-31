#if os(macOS)
import SwiftUI
import UIResourceCore

struct LibrarySidebar: View {
    @Environment(\.colorScheme) private var scheme
    private var ink: Color { scheme == .dark ? Color(white:0.93) : Color(white:0.12) }
    private var accent: Color { scheme == .dark ? Color(red:1,green:0.35,blue:0.46) : Color(red:0.84,green:0.07,blue:0.23) }
    let library: ResourceLibrary
    @Binding var category: String
    @Binding var search: String
    let count: Int
    let openEditor: () -> Void
    let openMovie: () -> Void
    let openDevice: () -> Void

    private let symbols = ["整屏模板":"rectangle.stack","我的组件":"square.stack.3d.up","UI 控件":"switch.2",
                           "开机动画":"film","门锁安全":"lock","系统状态":"battery.75percent","交互导航":"arrowshape.turn.up.right",
                           "多媒体与功能":"play.rectangle","导入图片":"photo","门锁传感器":"sensor","设备扩展":"cpu"]

    private func row(_ name:String, _ symbol:String) -> some View {
        let active = category == name
        return Button {
            category = name
            search = ""
        } label: {
            HStack(spacing:9) {
                Image(systemName:symbol).foregroundStyle(accent).frame(width:20)
                Text(name).lineLimit(1).foregroundStyle(ink)
                Spacer()
                if name == ResourceLibrary.queue {
                    Text("\(count)").font(.caption.monospacedDigit()).foregroundStyle(ink.opacity(0.8))
                }
            }.padding(.horizontal,9).frame(height:30)
                .background(Color.primary.opacity(active ? 0.11 : 0),in:RoundedRectangle(cornerRadius:7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
    }

    var body: some View {
        VStack(spacing:0) {
            StudioSearch(prompt:"搜索名称、汉字或 ID",query:$search).padding(12)
            ScrollView {
                VStack(alignment:.leading,spacing:2) {
                    row(ResourceLibrary.home,"square.grid.2x2.fill")
                    row(ResourceLibrary.all,"square.stack")
                    row(ResourceLibrary.queue,"checkmark.circle")
                    Text("资源库").font(.caption.bold()).foregroundStyle(ink.opacity(0.72)).padding(.leading,10).padding(.top,16)
                    ForEach(library.categories.filter { !$0.contains("字库") },id:\.self) { name in
                        row(name,symbols[name] ?? "folder")
                    }
                    Text("字库").font(.caption.bold()).foregroundStyle(ink.opacity(0.72)).padding(.leading,10).padding(.top,16)
                    ForEach(library.categories.filter { $0.contains("字库") },id:\.self) { name in
                        row(name,"character.book.closed")
                    }
                }.padding(.horizontal,10).padding(.bottom,10)
            }
            Divider()
            VStack(alignment:.leading,spacing:10) {
                Button(action:openEditor) { Label("页面编辑器",systemImage:"square.and.pencil") }
                Button(action:openMovie) { Label("动画工作室",systemImage:"film.stack") }
                Button(action:openDevice) { Label("设备连接",systemImage:"cable.connector") }
            }.buttonStyle(.plain).foregroundStyle(ink).frame(maxWidth:.infinity,alignment:.leading).padding(16)
        }.background(Color(nsColor:.windowBackgroundColor)).navigationSplitViewColumnWidth(min:180,ideal:202,max:260)
    }
}

struct LibraryArt: View {
    let asset: Asset
    var body: some View {
        let mask = asset.kind == .glyph || asset.kind == .icon
        let hue = Double((asset.id % 17) * 7 % 17)/17
        let shape = RoundedRectangle(cornerRadius:9,style:.continuous)
        ZStack {
            if mask || asset.kind == .component {
                LinearGradient(colors:[Color(hue:hue,saturation:0.65,brightness:0.62),
                                       Color(hue:hue,saturation:0.68,brightness:0.25)],
                               startPoint:.topLeading,endPoint:.bottomTrailing)
            } else { Color.black }
            GeometryReader { bounds in
                Thumb(raster:asset.raster)
                    .padding(mask ? min(bounds.size.width,bounds.size.height)*0.23 : asset.kind == .component ? bounds.size.width*0.1 : 0)
                    .frame(width:bounds.size.width,height:bounds.size.height)
            }
        }.clipShape(shape).overlay(shape.stroke(.primary.opacity(0.10),lineWidth:0.7))
    }
}

struct LibraryTile: View {
    let asset: Asset
    let focused: Bool
    let checked: Bool
    let list: Bool
    let choose: () -> Void
    let toggle: () -> Void
    @State private var hover = false

    var body: some View {
        let size = "\(asset.raster.width) × \(asset.raster.height)"
        let art = LibraryArt(asset:asset).aspectRatio(1,contentMode:.fit)
        let details = VStack(alignment:.leading,spacing:3) {
            Text(asset.libraryTitle).font(.body.weight(.medium))
            Text(list ? asset.name : size).font(.caption).foregroundStyle(.secondary)
        }.lineLimit(1)
        let check = Button(action:toggle) {
            Image(systemName:checked ? "checkmark.circle.fill" : "plus.circle.fill")
                .symbolRenderingMode(.palette).foregroundStyle(.white,checked ? Color.pink : Color.black.opacity(0.64))
                .font(.system(size:18)).padding(5)
        }.buttonStyle(.plain).accessibilityLabel(checked ? "取消勾选" : "勾选导出")
        Group {
            if list {
                HStack {
                    art.frame(width:42,height:42)
                    details
                    Spacer()
                    Text(size).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    check
                }.padding(6).background(Color.pink.opacity(focused ? 0.14 : hover ? 0.06 : 0),in:RoundedRectangle(cornerRadius:8))
            } else {
                VStack(alignment:.leading,spacing:8) {
                    art.overlay(RoundedRectangle(cornerRadius:10).strokeBorder(Color.pink,lineWidth:focused ? 3 : 0))
                        .overlay(alignment:.bottomTrailing) { check.opacity(hover || checked || focused ? 1 : 0.76) }
                    details
                }
            }
        }.contentShape(Rectangle()).onHover { hover = $0 }.onTapGesture(perform:choose)
            .help(asset.name + " · " + size)
            .accessibilityAction(named:"预览",choose)
    }
}
#endif
