import Foundation
import UICompiler

public struct MovieFrame: Codable, Sendable {
    public let pixels: Data
    public var milliseconds: UInt16
    private let crc: UInt32

    public init(_ image: Raster, ms: UInt16) throws {
        guard image.width == 240, image.height == 240, ms > 0 else { throw ProjectError.invalid }
        let data = PixelFormat.rgb565.encode(image)
        pixels = data
        milliseconds = ms
        crc = Pack.crc32(data)
    }

    public func validate() throws {
        guard milliseconds > 0, pixels.count == 115200, Pack.crc32(pixels) == crc
        else { throw ProjectError.invalid }
    }

    public func image() -> Raster { region(0,0,240,240) }

    private func region(_ x:Int,_ y:Int,_ w:Int,_ h:Int) -> Raster {
        var out = Raster(w,h)
        for j in 0..<h {
            for i in 0..<w {
                let k = ((y+j)*240+x+i)*2
                let v = Int(pixels[k])*256 + Int(pixels[k+1])
                let red = v>>11, green = (v>>5)&63, blue = v&31
                out.pixel(i,j,RGBA(UInt8(red*255/31),UInt8(green*255/63),UInt8(blue*255/31)))
            }
        }
        return out
    }

    func patch(index:Int,previous:MovieFrame?) -> Asset {
        let box: UInt32 = pixels.withUnsafeBytes { (next:UnsafeRawBufferPointer) in
            guard let previous else { return 0xefef0000 }
            return previous.pixels.withUnsafeBytes { (old:UnsafeRawBufferPointer) in
                uif_dirty(old.bindMemory(to:UInt8.self).baseAddress,next.bindMemory(to:UInt8.self).baseAddress)
            }
        }
        let xy = UInt16(truncatingIfNeeded:box)
        let x = Int(xy & 255), y = Int(xy >> 8)
        let w = Int((box>>16)&255)+1, h = Int(box>>24)+1
        let raster = xy == 65535 ? Raster(1,1,background:.black) : region(x,y,w,h)
        return Asset(id:0x05000000+UInt32(index),name:String(format:"frame_%03d",index),
                     category:"动画时间轴",kind:.animation,raster:raster,advance:xy,duration:milliseconds)
    }
}

public enum AnimationCompiler {
    public static func validate(_ frames:[MovieFrame]) throws {
        guard (1...240).contains(frames.count) else { throw ProjectError.invalid }
        for frame in frames { try frame.validate() }
    }
    public static func patches(_ frames:[MovieFrame], delta:Bool = true) throws -> [Asset] {
        try validate(frames)
        return frames.indices.map { i in
            frames[i].patch(index:i,previous:delta && i>0 ? frames[i-1] : nil)
        }
    }
    public static func boot() throws -> [MovieFrame] {
        try StudioProject.defaults.filter { $0.kind == .animation }.sorted { $0.id < $1.id }
            .map { try MovieFrame($0.raster,ms:$0.duration) }
    }
    public static func export(_ frames:[MovieFrame], delta:Bool = true, to folder:URL,
                              capacity:Int, base:UInt32) throws -> PackManifest {
        let items = try patches(frames,delta:delta)
        return try Pack.export(items,to:folder,format:.rgb565,capacity:capacity,
                               baseAddress:base,compact:true)
    }
}
