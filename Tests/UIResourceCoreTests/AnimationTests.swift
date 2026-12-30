import XCTest
@testable import UIResourceCore

final class AnimationTests: XCTestCase {
    func testMovieStorageAndDirtyArea() throws {
        var p = StudioProject()
        var r = Raster(240,240,background:.black)
        p.movie = [try MovieFrame(r,ms:50)]
        r.pixel(239,239,.red)
        p.movie.append(try MovieFrame(r,ms:75))
        p.movie.append(try MovieFrame(r,ms:700))
        let q = try StudioProject(data:p.encoded())
        let items = try AnimationCompiler.patches(q.movie)
        XCTAssertEqual(items.map(\.duration),[50,75,700])
        XCTAssertEqual(items.map(\.advance),[0,0xefef,0xffff])
        XCTAssertEqual(items.map { $0.raster.width },[240,1,1])
        XCTAssertEqual(PixelFormat.rgb565.encode(items[1].raster),
                       PixelFormat.rgb565.encode(Raster(1,1,background:.red)))
        XCTAssertEqual(try AnimationCompiler.patches(q.movie,delta:false)[2].raster.width,240)
        p.movie[0].milliseconds = 0
        XCTAssertThrowsError(try p.encoded())
        XCTAssertThrowsError(try AnimationCompiler.patches([]))
        XCTAssertThrowsError(try MovieFrame(Raster(32,32),ms:1))
    }
    func testBootFixture() throws {
        let frames = try AnimationCompiler.boot()
        XCTAssertEqual(frames.count,12)
        XCTAssertEqual(frames.reduce(0) { $0+Int($1.milliseconds) },2680)
        let items = try AnimationCompiler.patches(frames)
        let d = try Pack.compressed(items,format:.rgb565).0
        try Pack.verify(d)
        XCTAssertEqual(d.count,16500)
        XCTAssertEqual(items.last?.advance,65535)
        XCTAssertThrowsError(try Pack.compressed(items,format:.rgb565,capacity:16499))
    }
}
