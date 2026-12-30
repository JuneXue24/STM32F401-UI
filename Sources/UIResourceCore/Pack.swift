import Foundation
public enum PixelFormat: UInt8, CaseIterable, Sendable { case mono1=1, a8=2, rgb565=3
    public var label:String{switch self{case .mono1:return "MONO1";case .a8:return "A8";case .rgb565:return "RGB565"}}
    public static func automatic(_ a:Asset)->Self { if a.kind == .glyph && a.id >= 0x40000000 { return .a8 }; return a.kind == .glyph || a.kind == .icon ? .mono1 : .rgb565 }
    public func encode(_ r:Raster, background:RGBA = .black, threshold:UInt8=128, luminanceMask:Bool=false)->Data {
        var out=Data();let stride=(r.width+7)/8
        if self == .mono1 {out=Data(repeating:0,count:stride*r.height)}
        for y in 0..<r.height {for x in 0..<r.width{let p=r.pixel(x,y);let mask=luminanceMask ? UInt8(((Int(p.r)*77+Int(p.g)*150+Int(p.b)*29+128)/256)*Int(p.a)/255) : p.a;switch self {
        case .mono1:if mask>=threshold{out[y*stride+x/8] |= UInt8(0x80 >> (x%8))}
        case .a8:out.append(mask)
        case .rgb565:let a=Int(p.a);func blend(_ s:UInt8,_ b:UInt8)->UInt16{UInt16((Int(s)*a+Int(b)*(255-a)+127)/255)};let v=(blend(p.r,background.r)>>3)<<11 | (blend(p.g,background.g)>>2)<<5 | (blend(p.b,background.b)>>3);out.append(UInt8(v>>8));out.append(UInt8(v&255))
        }}};return out
    }
}
public struct PackEntry: Codable, Sendable {
    public let id:UInt32, name:String, category:String, kind:UInt8, format:UInt8, width:UInt16, height:UInt16, stride:UInt16, advance:UInt16, duration:UInt16, offset:UInt32, length:UInt32, crc32:UInt32
    public var codec:UInt8? = nil
    public var sharedWith:UInt32? = nil
}
public struct PackManifest: Codable, Sendable {public let version:Int, totalBytes:Int, capacity:Int, baseAddress:UInt32, entries:[PackEntry]; public var originalBytes:Int? = nil }
public enum PackError: LocalizedError {case duplicate, capacity, empty, invalid
    public var errorDescription:String?{switch self{case .duplicate:return "资源 ID 重复";case .capacity:return "资源包超出 Flash 分区容量";case .empty:return "没有待导出资源";case .invalid:return "资源包格式或 CRC 无效"}}
}
extension Data {
    mutating func u16(_ v:UInt16){append(UInt8(v&255));append(UInt8(v>>8))}
    mutating func u32(_ v:UInt32){u16(UInt16(v&65535));u16(UInt16(v>>16))}
    func r16(_ o:Int)->UInt16{UInt16(self[o]) | UInt16(self[o+1])<<8}
    func r32(_ o:Int)->UInt32{UInt32(r16(o)) | UInt32(r16(o+2))<<16}
}
public enum Pack {
    public static let capacity=6*1024*1024, headerSize=32, entrySize=32
    private static let crcTable:[UInt32]=(0..<256).map{v in var x=UInt32(v);for _ in 0..<8{x=(x&1)==1 ? (x>>1)^0xEDB88320 : x>>1};return x}
    public static func crc32(_ d:Data)->UInt32 {var c:UInt32=0xFFFFFFFF;for b in d{c=(c>>8)^crcTable[Int((c^UInt32(b))&255)]};return c^0xFFFFFFFF}
    public static func build(_ assets:[Asset], format:PixelFormat?=nil, capacity:Int=capacity, baseAddress:UInt32=0x200000, background:RGBA = .black) throws ->(Data,PackManifest) {
        guard !assets.isEmpty else{throw PackError.empty};guard Set(assets.map(\.id)).count==assets.count else{throw PackError.duplicate};guard capacity>=32,capacity<=Int(UInt32.max),assets.count<=(capacity-32)/32 else{throw PackError.capacity}
        let sorted=assets.sorted{$0.id<$1.id};let start=32+32*sorted.count;var body=Data(),index=Data(),entries:[PackEntry]=[]
        for a in sorted {let f=format ?? .automatic(a);let stride=f == .mono1 ? (a.raster.width+7)/8 : a.raster.width*(f == .rgb565 ? 2:1);let rawLength=stride*a.raster.height;let pad=(4-rawLength%4)%4;guard start+body.count+rawLength+pad<=capacity else{throw PackError.capacity};let raw=f.encode(a.raster,background:background,luminanceMask:a.kind != .glyph && a.kind != .icon && f != .rgb565);let e=PackEntry(id:a.id,name:a.name,category:a.category,kind:a.kind.rawValue,format:f.rawValue,width:UInt16(a.raster.width),height:UInt16(a.raster.height),stride:UInt16(stride),advance:a.advance,duration:a.duration,offset:UInt32(start+body.count),length:UInt32(raw.count),crc32:crc32(raw));entries.append(e);index.u32(e.id);index.append(e.kind);index.append(e.format);index.u16(e.width);index.u16(e.height);index.u16(e.stride);index.u16(e.advance);index.u16(e.duration);index.u32(e.offset);index.u32(e.length);index.u32(e.crc32);index.u32(0);body.append(raw);body.append(Data(repeating:0,count:pad))}
        index.append(body);var data=Data("UIF1".utf8);data.u16(1);data.u16(32);data.u32(UInt32(entries.count));data.u32(32);data.u32(UInt32(start));data.u32(UInt32(32+index.count));data.u32(crc32(index));data.u32(0);data.append(index);return (data,PackManifest(version:1,totalBytes:data.count,capacity:capacity,baseAddress:baseAddress,entries:entries))
    }
    public static func verify(_ d:Data)throws {
        if d.starts(with: "UIF2".utf8) { try verifyCompressed(d); return }
        guard d.count>=32,String(data:d.prefix(4),encoding:.ascii)=="UIF1",d.r16(4)==1,d.r16(6)==32,d.r32(12)==32,d.r32(20)==d.count else{throw PackError.invalid}
        let n=Int(d.r32(8)),start=Int(d.r32(16));guard n>0,n<=(d.count-32)/32,start==32+n*32,start<=d.count,crc32(Data(d.dropFirst(32)))==d.r32(24) else{throw PackError.invalid};var last:UInt32=0;var end=start
        for i in 0..<n{let o=32+i*32,id=d.r32(o),kind=d[o+4],f=d[o+5],w=Int(d.r16(o+6)),h=Int(d.r16(o+8)),s=Int(d.r16(o+10)),p=Int(d.r32(o+16)),l=Int(d.r32(o+20));guard (i==0 || id>last),(1...6).contains(kind),(1...3).contains(f),(1...1024).contains(w),(1...1024).contains(h),s==(f==1 ? (w+7)/8:w*(f==3 ? 2:1)),l==s*h,p==end,p<=d.count,l<=d.count-p,crc32(Data(d[p..<p+l]))==d.r32(o+24) else{throw PackError.invalid};last=id;end=p+l+(4-l%4)%4;guard end<=d.count else{throw PackError.invalid}}
        guard end==d.count else{throw PackError.invalid}
    }
    public static func header(_ m:PackManifest)->String {
        var s="#ifndef UI_ASSETS_H\n#define UI_ASSETS_H\n#include <stdint.h>\n#define UI_PACK_BYTES \(m.totalBytes)u\n#define UI_PACK_SUGGESTED_BASE 0x\(String(m.baseAddress,radix:16))u\n"
        for e in m.entries{let name=e.name.uppercased().unicodeScalars.map{ (65...90).contains($0.value)||(48...57).contains($0.value) ? String($0):"_"}.joined();s+="#define UI_\(name)_\(String(e.id,radix:16).uppercased()) 0x\(String(e.id,radix:16))u\n"};return s+"#endif\n"
    }
    public static func export(_ assets:[Asset], to folder:URL, format:PixelFormat?=nil, capacity:Int=capacity,baseAddress:UInt32=0x200000,background:RGBA = .black, compact:Bool = false)throws ->PackManifest {
        let (d,m) = try (compact
            ? compressed(assets,format:format,capacity:capacity,baseAddress:baseAddress,background:background)
            : build(assets,format:format,capacity:capacity,baseAddress:baseAddress,background:background))
        try verify(d)
        let fm=FileManager.default;try fm.createDirectory(at:folder,withIntermediateDirectories:true);let encoder=JSONEncoder();encoder.outputFormatting=[.prettyPrinted,.sortedKeys];try d.write(to:folder.appendingPathComponent("ui_assets.bin"),options:.atomic);try encoder.encode(m).write(to:folder.appendingPathComponent("ui_assets.json"),options:.atomic);try header(m).write(to:folder.appendingPathComponent("ui_assets.h"),atomically:true,encoding:.utf8);try notoLicense.write(to:folder.appendingPathComponent("NOTO-LICENSE.txt"),atomically:true,encoding:.utf8);return m}
}
