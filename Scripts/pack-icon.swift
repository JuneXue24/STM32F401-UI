import Foundation
import ImageIO

// ICNS records contain a four-character tag, big-endian record length and PNG data.
func record(_ tag: String, _ payload: Data) -> Data {
    var length = UInt32(payload.count + 8).bigEndian
    return Data(tag.utf8) + withUnsafeBytes(of: &length) { Data($0) } + payload
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let target = URL(fileURLWithPath: CommandLine.arguments[2])
var entries = Data()
for (size, standard, retina) in [(16,"icp4","ic11"), (32,"icp5","ic12"),
                                 (128,"ic07","ic13"), (256,"ic08","ic14"), (512,"ic09","ic10")] {
    for (suffix, tag) in [("", standard), ("@2x", retina)] {
        let path = folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
        entries += record(tag, try Data(contentsOf: path))
    }
}
let icon = record("icns", entries)
guard let source = CGImageSourceCreateWithData(icon as CFData, nil) else {
    fatalError("无法读取应用图标")
}
let widths = Set((0..<CGImageSourceGetCount(source)).compactMap {
    CGImageSourceCreateImageAtIndex(source, $0, nil)?.width
})
guard widths == [16, 32, 64, 128, 256, 512, 1024] else {
    fatalError("图标分辨率不完整：\(widths)")
}
try icon.write(to: target, options: .atomic)
print("图标校验通过：\(widths.sorted())")
