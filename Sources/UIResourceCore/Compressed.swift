import Foundation
import UICompiler

public extension Pack {
    static func compressed(_ assets:[Asset],format:PixelFormat? = nil,
                           capacity:Int = Pack.capacity,baseAddress:UInt32 = 0x200000,
                           background:RGBA = .black) throws -> (Data,PackManifest) {
        let (source,manifest) = try build(assets,format:format,capacity:256*1024*1024,
                                          baseAddress:baseAddress,background:background)
        var result = Data(count:source.count)
        let length = UInt32(source.count)
        let size: UInt32 = source.withUnsafeBytes { (input: UnsafeRawBufferPointer) in
            result.withUnsafeMutableBytes { (output: UnsafeMutableRawBufferPointer) in
                uif_compile(input.bindMemory(to:UInt8.self).baseAddress,length,
                            output.bindMemory(to:UInt8.self).baseAddress,length)
            }
        }
        guard size > 0 else { throw PackError.invalid }
        guard Int(size) <= capacity else { throw PackError.capacity }
        result.count = Int(size)
        let entries = manifest.entries.enumerated().map { pair -> PackEntry in
            let e = pair.element
            let i = 32 + pair.offset * 32
            var entry = PackEntry(id:e.id,name:e.name,category:e.category,kind:e.kind,format:e.format,
                                  width:e.width,height:e.height,stride:e.stride,advance:e.advance,
                                  duration:e.duration,offset:result.r32(i+16),length:result.r32(i+20),
                                  crc32:result.r32(i+24))
            entry.codec = result[i+28]
            let reference = Int(result.r32(i+28) >> 8)
            if reference > 0 { entry.sharedWith = manifest.entries[reference-1].id }
            return entry
        }
        var report = PackManifest(version:2,totalBytes:Int(size),capacity:capacity,
                                  baseAddress:baseAddress,entries:entries)
        report.originalBytes = source.count
        return (result,report)
    }

    static func verifyCompressed(_ data:Data) throws {
        guard let length = UInt32(exactly:data.count) else { throw PackError.invalid }
        let rc = data.withUnsafeBytes { (buf:UnsafeRawBufferPointer) in
            uif_validate(buf.bindMemory(to:UInt8.self).baseAddress,length)
        }
        guard rc == 0 else { throw PackError.invalid }
    }
}
