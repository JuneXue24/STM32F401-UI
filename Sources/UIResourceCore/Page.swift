import Foundation

public struct PageLayer: Codable, Identifiable, Sendable {
    public var id = UUID()
    public let source: UInt32
    public var x, y, width, height: Int
    public var groupID: UUID?
    public var label: String?
    public var locked: Bool?
    public var visible = true
    public var tint = 0

    public init(_ asset: Asset,display:Display = .smartLock) {
        source = asset.id
        let w = asset.raster.width, h = asset.raster.height
        let k = min(1.0,min(Double(display.width)/Double(w),Double(display.height)/Double(h)))
        let dw = max(1,Int(Double(w)*k)), dh = max(1,Int(Double(h)*k))
        width = dw
        height = dh
        x = (display.width-dw)/2
        y = (display.height-dh)/2
    }
    public mutating func move(toX px:Int,y py:Int,display:Display = .smartLock) {
        x = min(display.width-1,max(1-width,px))
        y = min(display.height-1,max(1-height,py))
    }
}

public struct StudioPage: Codable, Sendable {
    public static let colors: [RGBA] = [.clear,.white,.black,.blue,.green,.red,.gray,
                                        RGBA(255,185,65),RGBA(17,25,40),RGBA(78,222,215)]
    public static let pageID: UInt32 = 0x03000000
    public var layers: [PageLayer] = []
    private var live: [LiveField]?
    public var fields: [LiveField] {
        get { live ?? LiveField.defaults }
        set { live = newValue }
    }
    public var background = 2
    public var showInk = true
    private var target: Display?
    public var display:Display { target ?? .smartLock }
    public private(set) var ink:Data
    public init(display:Display = .smartLock) {
        target = display == .smartLock ? nil : display
        ink = Data(repeating:0,count:display.width*display.height)
        if display != .smartLock {
            live = LiveField.defaults.map { item in
                var f = item
                f.width = min(display.width,item.width)
                f.x = min(display.width-f.width,item.x*display.width/240)
                f.y = min(display.height-f.height,item.y*display.height/240)
                return f
            }
        }
    }

    public func validate(assets: [Asset]) throws {
        try validateEditing()
        let ids = Set(assets.map(\.id))
        guard fields.count == 4, fields.allSatisfy({  $0.fits(display) }), layers.count <= 64, Set(layers.map(\.id)).count == layers.count,
              (1..<Self.colors.count).contains(background),
              ink.count == display.width*display.height, ink.allSatisfy({ Int($0) < Self.colors.count })
        else { throw ProjectError.invalid }
        for l in layers {
            guard ids.contains(l.source), (1...display.width).contains(l.width), (1...display.height).contains(l.height),
                  (1-l.width..<display.width).contains(l.x), (1-l.height..<display.height).contains(l.y),
                  Self.colors.indices.contains(l.tint) else { throw ProjectError.invalid }
        }
    }

    mutating func scaleInk(from source:StudioPage,width:Int,height:Int,dx:Int,dy:Int) {
        guard source.ink.contains(where:{ $0 != 0 }) else { return }
        let sw=source.display.width,sh=source.display.height,stride=display.width
        var pixels=Data(repeating:0,count:ink.count)
        for y in 0..<height {
            let sourceRow = (y*sh/height)*sw
            let row = (dy+y)*stride+dx
            for x in 0..<width { pixels[row+x]=source.ink[sourceRow+x*sw/width] }
        }
        ink=pixels
    }

    public mutating func clearInk() { ink = Data(repeating:0,count:display.width*display.height) }

    public mutating func stroke(from a:(Int,Int), to b:(Int,Int), color:Int, size:Int) {
        guard Self.colors.indices.contains(color), (1...15).contains(size),
              (0..<display.width).contains(a.0), (0..<display.width).contains(b.0),
              (0..<display.height).contains(a.1), (0..<display.height).contains(b.1) else { return }
        let dx = b.0-a.0, dy = b.1-a.1
        let n = max(1,max(abs(dx),abs(dy)))
        for step in 0...n {
            let x = a.0 + dx*step/n - size/2
            let y = a.1 + dy*step/n - size/2
            for j in max(0,y)..<min(display.height,y+size) {
                for i in max(0,x)..<min(display.width,x+size) { ink[j*display.width+i] = UInt8(color) }
            }
        }
    }

    public func render(_ assets:[Asset]) throws -> Raster {
        try composite(assets, transparent: false)
    }

    func composite(_ assets: [Asset], transparent: Bool) throws -> Raster {
        try validate(assets:assets)
        var r = Raster(display.width,display.height,background:transparent ? .clear : Self.colors[background])
        for l in layers where l.visible {
            guard let a = assets.first(where:{ $0.id == l.source }) else { throw ProjectError.invalid }
            let src = a.raster.width == l.width && a.raster.height == l.height
                ? a.raster : a.raster.resized(l.width,l.height)
            r.blit(src,l.x,l.y,l.tint == 0 ? nil : Self.colors[l.tint])
        }
        if showInk {
            for (i,c) in ink.enumerated() where c != 0 { r.pixel(i%display.width,i/display.width,Self.colors[Int(c)]) }
        }
        return r
    }
}

public extension StudioProject {
    func pageAsset() throws -> Asset {
        Asset(id:active,name:title.isEmpty ? "custom_page" : title,category:"自定义页面",
              kind:.screen,raster:try page.render(assets))
    }

    func pageAssets(compact:Bool = false) throws -> [Asset] {
        guard partition > 0, compact || partition >= pageBytes else { throw PackError.capacity }
        return try sheets.map { sheet in
            Asset(id:sheet.id,name:sheet.title.isEmpty ? "custom_page" : sheet.title,
                  category:"自定义页面",kind:.screen,raster:try sheet.content.render(assets))
        }
    }

    func exportPages(to url:URL) throws -> PackManifest {
        guard let base = UInt32(baseHex,radix:16) else { throw ProjectError.invalid }
        return try Pack.export(pageAssets(),to:url,format:.rgb565,capacity:partition,baseAddress:base)
    }

    func exportPage(to url:URL) throws -> PackManifest {
        guard partition > 0, let base = UInt32(baseHex,radix:16) else { throw ProjectError.invalid }
        return try Pack.export([pageAsset()],to:url,format:.rgb565,capacity:partition,baseAddress:base)
    }
}
