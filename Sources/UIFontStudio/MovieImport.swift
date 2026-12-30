#if os(macOS)
import Foundation
import CoreGraphics
import ImageIO
import AVFoundation
import UIResourceCore

enum MovieImport {
    enum Failure: LocalizedError {
        case tooLong, unreadable
        var errorDescription: String? {
            switch self {
            case .tooLong: return "超过 240 帧。请缩短素材或降低视频采样帧率。"
            case .unreadable: return "无法读取画面，请检查文件格式、编码和时长。"
            }
        }
    }

    static func frame(_ image:CGImage, fill:Bool, ms:Int) throws -> MovieFrame {
        var bytes = [UInt8](repeating:0,count:240*240*4)
        try bytes.withUnsafeMutableBytes { (buf:UnsafeMutableRawBufferPointer) in
            guard let space = CGColorSpace(name:CGColorSpace.sRGB),
                  let ctx = CGContext(data:buf.baseAddress,width:240,height:240,
                        bitsPerComponent:8,bytesPerRow:960,space:space,
                        bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
            else { throw Failure.unreadable }
            ctx.setFillColor(red:0,green:0,blue:0,alpha:1)
            ctx.fill(CGRect(x:0,y:0,width:240,height:240))
            let w = CGFloat(image.width), h = CGFloat(image.height)
            let s = 240 / (fill ? min(w,h) : max(w,h))
            ctx.interpolationQuality = .high
            ctx.draw(image,in:CGRect(x:(240-w*s)/2,y:(240-h*s)/2,width:w*s,height:h*s))
        }
        guard let r = Raster(width:240,height:240,rgba:bytes) else { throw Failure.unreadable }
        return try MovieFrame(r,ms:UInt16(clamping:max(1,ms)))
    }

    static func read(_ url:URL, fps:Int, fill:Bool) async throws -> [MovieFrame] {
        var frames = [MovieFrame]()
        if url.pathExtension.lowercased() == "gif" {
            guard let source = CGImageSourceCreateWithURL(url as CFURL,nil) else { throw Failure.unreadable }
            let count = CGImageSourceGetCount(source)
            guard count <= 240 else { throw Failure.tooLong }
            for i in 0..<count {
                try Task.checkCancellation()
                let item = try autoreleasepool { () throws -> MovieFrame in
                    let props = CGImageSourceCopyPropertiesAtIndex(source,i,nil) as? [CFString:Any]
                    let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString:Any]
                    let value = gif?[kCGImagePropertyGIFUnclampedDelayTime] ?? gif?[kCGImagePropertyGIFDelayTime]
                    let seconds = (value as? NSNumber)?.doubleValue ?? 0.1
                    let ms = seconds.isFinite && seconds>0 ? Int((min(seconds,65.535)*1000).rounded()) : 100
                    guard let image = CGImageSourceCreateImageAtIndex(source,i,nil) else { throw Failure.unreadable }
                    return try frame(image,fill:fill,ms:ms)
                }
                frames.append(item)
            }
        } else {
            let video = AVURLAsset(url:url)
            let duration = try await video.load(.duration)
            let seconds = duration.seconds
            guard seconds.isFinite,seconds>0,fps>0 else { throw Failure.unreadable }
            guard seconds*Double(fps)<=240 else { throw Failure.tooLong }
            let generator = AVAssetImageGenerator(asset:video)
            generator.appliesPreferredTrackTransform = true
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            for i in 0..<Int(ceil(seconds*Double(fps))) {
                try Task.checkCancellation()
                let time = CMTime(value:Int64(i),timescale:Int32(fps))
                let sample = try await generator.image(at:time)
                let end = min(seconds,Double(i+1)/Double(fps))
                let ms = Int((end*1000).rounded()) - Int((time.seconds*1000).rounded())
                frames.append(try frame(sample.image,fill:fill,ms:ms))
            }
        }
        guard !frames.isEmpty else { throw Failure.unreadable }
        return frames
    }
}
#endif
