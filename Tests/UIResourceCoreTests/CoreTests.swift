import XCTest
@testable import UIResourceCore
final class CoreTests:XCTestCase {
    func testFormats(){var r=Raster(9,1);r.pixel(0,0,.white);r.pixel(8,0,.white);XCTAssertEqual(Array(PixelFormat.mono1.encode(r)),[128,128]);XCTAssertEqual(Array(PixelFormat.a8.encode(r)),[255,0,0,0,0,0,0,0,255]);var c=Raster(3,1);c.pixel(0,0,RGBA(255,0,0));c.pixel(1,0,RGBA(0,255,0));c.pixel(2,0,RGBA(0,0,255));XCTAssertEqual(Array(PixelFormat.rgb565.encode(c)),[0xF8,0,0x07,0xE0,0,0x1F])}
    func testCatalog()throws{let a=Catalog.all();XCTAssertEqual(a.filter{$0.kind == .glyph}.count,447);XCTAssertEqual(a.filter{$0.kind == .icon}.count,74);XCTAssertEqual(a.filter{$0.kind == .screen}.count,24);XCTAssertEqual(a.filter{$0.kind == .component}.count,20);XCTAssertEqual(a.filter{$0.kind == .animation}.count,12);let (d,m)=try Pack.build(a);try Pack.verify(d);XCTAssertLessThan(d.count,Pack.capacity);XCTAssertEqual(m.entries.count,577)}
    func testCRCAndCorruption()throws{XCTAssertEqual(Pack.crc32(Data("123456789".utf8)),0xCBF43926);let a=Catalog.all()[0];var (d,_)=try Pack.build([a]);d[d.count-1]^=1;XCTAssertThrowsError(try Pack.verify(d));XCTAssertThrowsError(try Pack.build([a,a]));XCTAssertThrowsError(try Pack.build([a],capacity:32))}
    func testStable(){let a=Catalog.all();let first=try! Pack.build(Array(a.prefix(3))).0;let second=try! Pack.build(Array(a.prefix(3).reversed())).0;XCTAssertEqual(first,second)}
}
