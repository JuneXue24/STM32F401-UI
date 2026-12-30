import Foundation
import UICompiler

public final class LinkSession: @unchecked Sendable {
    public struct Partition: Equatable,Sendable {
        public var base: UInt32 = 0
        public var span: UInt32 = 0
        public init() {}
    }
    public struct Failure: LocalizedError {
        public let code:Int32
        public var errorDescription:String? {
            switch code {
            case -1:return "串口无法打开或已被占用"
            case -2:return "串口已断开或传输失败"
            case -4:return "设备未应答，请检查接收端、波特率和连线"
            case -5:return "分区无效、已改变或空间不足，请重新读取"
            case -6:return "回读与本地资源包不一致"
            case -7:return "已在扇区边界停止。重新上传可继续。"
            case -8:return "本地 UIF 包无效或超出容量"
            case -101:return "设备未允许写入，请检查本地更新模式"
            case -102:return "设备拒绝了越界或未对齐的请求"
            case -103:return "更新会话已失效"
            case -104:return "设备报告 Flash 操作失败"
            default:return "串口协议错误（\(code)）"
            }
        }
    }
    public typealias Observer = @Sendable (UInt32,UInt32,UInt32,UInt32) -> Void
    private let observer:Observer
    private let lock = NSLock()
    private var cancelled = false
    public init(observer:@escaping Observer) { self.observer=observer }
    public func cancel() { lock.lock(); cancelled=true; lock.unlock() }
    private func notify(_ done:UInt32,_ size:UInt32,_ skipped:UInt32,_ retries:UInt32) -> Int32 {
        observer(done,size,skipped,retries)
        lock.lock(); defer { lock.unlock() }
        return cancelled ? 1 : 0
    }
    public func run(path:String, baud:Int, mode:Int32, data:Data, expected:Partition) throws -> Partition {
        var base=expected.base, span=expected.span
        guard let size=UInt32(exactly:data.count),let rate=Int32(exactly:baud) else { throw Failure(code:-8) }
        let handle=Unmanaged.passRetained(self)
        defer { handle.release() }
        let code = data.withUnsafeBytes { (buf:UnsafeRawBufferPointer) in
            dl_serial(path,rate,mode,buf.bindMemory(to:UInt8.self).baseAddress,size,&base,&span,
                      { ctx,done,total,skipped,retries in
                          guard let ctx else {return 1}
                          return Unmanaged<LinkSession>.fromOpaque(ctx).takeUnretainedValue()
                              .notify(done,total,skipped,retries)
                      },handle.toOpaque())
        }
        guard code==0 else { throw Failure(code:code) }
        var out=Partition()
        out.base=base;out.span=span
        return out
    }
}
public extension StudioProject {
    static func validateCompanion(_ m:PackManifest, data:Data) throws {
        guard data.count >= 32, m.totalBytes == data.count,
              m.version == Int(data.r16(4)), m.entries.count == Int(data.r32(8)),
              m.entries.count <= (data.count-32)/32 else { throw PackError.invalid }
        for (i,e) in m.entries.enumerated() {
            let p = 32+32*i
            guard e.id == data.r32(p), e.kind == data[p+4], e.format == data[p+5],
                  e.width == data.r16(p+6), e.height == data.r16(p+8),
                  e.stride == data.r16(p+10), e.advance == data.r16(p+12),
                  e.duration == data.r16(p+14), e.offset == data.r32(p+16),
                  e.length == data.r32(p+20), e.crc32 == data.r32(p+24),
                  (e.codec ?? 0) == data[p+28] else { throw PackError.invalid }
        }
    }

    static func copyFirmware(_ names:[String], to folder:URL) throws {
        let fm=FileManager.default
        let embedded=Bundle.main.resourceURL?.appendingPathComponent("RuntimeFiles")
        let source:URL
        if let embedded, fm.fileExists(atPath:embedded.appendingPathComponent("ui_runtime.c").path) {
            source=embedded
        } else {
            guard let res=Bundle.module.resourceURL else { throw CocoaError(.fileNoSuchFile) }
            source=res.appendingPathComponent("RuntimeFiles")
        }
        for name in names {
            guard !name.contains("/"), !name.hasPrefix(".") else { throw ProjectError.invalid }
            try fm.copyItem(at:source.appendingPathComponent(name),to:folder.appendingPathComponent(name))
        }
    }
    static func exportReceiver(to target:URL) throws {
        let fm=FileManager.default
        let temp=target.deletingLastPathComponent().appendingPathComponent(".tmp-"+UUID().uuidString)
        try fm.createDirectory(at:temp,withIntermediateDirectories:false)
        defer { try? fm.removeItem(at:temp) }
        try copyFirmware(["link_receiver.c","link_receiver.h","link_wire.h","link_port.example.c","DeviceLink.md"],to:temp)
        try fm.moveItem(at:temp,to:target)
    }
}
