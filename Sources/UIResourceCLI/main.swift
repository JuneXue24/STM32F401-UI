import Foundation
import UIResourceCore
let args=CommandLine.arguments
func samples(after count: Int) throws -> PreviewValues {
    var values = PreviewValues()
    if args.count > count {
        let file = try FileHandle(forReadingFrom:URL(fileURLWithPath:args[count+1]))
        defer { try? file.close() }
        try values.loadLabels(file.read(upToCount:16385) ?? Data())
    }
    return values
}
do {
if args.count == 4 && args[1] == "flash", let scope = FlashScope(rawValue:args[3]) {
    let project = try StudioProject(data:Data(contentsOf:URL(fileURLWithPath:args[2])))
    let report = try project.flashReport(scope)
    FileHandle.standardOutput.write(try report.json(reservations:project.flashReservations))
    FileHandle.standardOutput.write(Data([10]))
    if report.compressedBytes > project.partition { exit(3) }
} else if args.count == 5 && args[1] == "check-glyphs" && args[3] == "--labels" {
    let project = try StudioProject(data:Data(contentsOf:URL(fileURLWithPath:args[2])))
    let coverage = try project.previewValues(samples(after:3)).glyphCoverage(assets:project.assets)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
    FileHandle.standardOutput.write(try encoder.encode(coverage))
    FileHandle.standardOutput.write(Data([10]))
    if !coverage.missing.isEmpty { exit(3) }
} else if (args.count == 3 || (args.count == 5 && args[3] == "--labels")) && args[1] == "check-fields" {
    let project = try StudioProject(data:Data(contentsOf:URL(fileURLWithPath:args[2])))
    let audit = try project.auditFields(values:samples(after:3))
    FileHandle.standardOutput.write(try audit.reportData())
    FileHandle.standardOutput.write(Data([10]))
    if audit.issueCount > 0 { exit(3) }
} else if (args.count == 4 || (args.count == 6 && args[4] == "--labels")) && args[1] == "runtime" {
    let project = try StudioProject(data:Data(contentsOf:URL(fileURLWithPath:args[2])))
    let report = try project.exportRuntime(to:URL(fileURLWithPath:args[3],isDirectory:true),values:samples(after:4))
    print("UIF2 runtime: \(report.totalBytes) bytes")
} else if (args.count == 3 || args.count == 4) && args[1] == "movie" {
    var p = StudioProject()
    if args.count == 4 {
        p = try StudioProject(data:Data(contentsOf:URL(fileURLWithPath:args[2])))
    } else { p.movie = try AnimationCompiler.boot() }
    guard p.partition > 0, let base = UInt32(p.baseHex,radix:16) else { throw ProjectError.invalid }
    let report = try AnimationCompiler.export(p.movie,to:URL(fileURLWithPath:args[args.count-1],isDirectory:true),
                                              capacity:p.partition,base:base)
    print("UIF2 movie: \(report.totalBytes) bytes")
} else if args.count == 3 && args[1] == "compact" {
    let m = try Pack.export(Catalog.all(),to:URL(fileURLWithPath:args[2],isDirectory:true),compact:true)
    print("UIF2: \(m.originalBytes ?? 0) -> \(m.totalBytes) bytes")
} else if args.count == 4 && ["page","pages"].contains(args[1]) {
    let project = try StudioProject(data:Data(contentsOf:URL(fileURLWithPath:args[2])))
    let folder = URL(fileURLWithPath:args[3],isDirectory:true)
    let m = try (args[1] == "pages" ? project.exportPages(to:folder) : project.exportPage(to:folder))
    print("RGB565 page: \(m.totalBytes) bytes")
} else if args.count==3 && args[1]=="verify" {try Pack.verify(Data(contentsOf:URL(fileURLWithPath:args[2])));print("UIF valid")}
else if args.count==3 && args[1]=="export" {let m=try Pack.export(Catalog.all(),to:URL(fileURLWithPath:args[2],isDirectory:true));print("\(m.entries.count) resources, \(m.totalBytes) bytes / \(m.capacity)")}
else{print("Usage: uiresource flash <project> library|page|pages|runtime|movie | check-glyphs <project> --labels file.txt | check-fields <project> [--labels file.txt] | runtime <project> <new-directory> [--labels file.txt] | movie [project] <directory> | export/compact <directory> | verify <bin> | page/pages <project> <directory>");exit(2)}}catch{print(error.localizedDescription);exit(1)}
