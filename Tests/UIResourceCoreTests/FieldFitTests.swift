import XCTest
@testable import UIResourceCore

final class FieldFitTests: XCTestCase {
    func testAllRuntimeValuesWithUnequalGlyphs() throws {
        var assets = StudioProject().assets.filter { $0.kind == .glyph && $0.id < 128 }
        for i in assets.indices {
            assets[i].advance = UInt16(assets[i].id % 9)
            assets[i].raster = Raster(Int(assets[i].id % 11)+3,Int(assets[i].id % 7)+10)
        }
        let glyphs = Dictionary(uniqueKeysWithValues:assets.map { ($0.id,$0) })
        let strings = [(0..<1440).map { String(format:"%02d:%02d",$0/60,$0%60) },
                       (0...100).map { "\($0)%" },(0...12).map { String(repeating:"*",count:$0) }]
        for (slot,values) in strings.enumerated() {
            var width = 0, height = 0
            for value in values {
                var pen = 0
                for c in value.unicodeScalars {
                    let g = try XCTUnwrap(glyphs[c.value])
                    width = max(width,pen+g.raster.width)
                    height = max(height,g.raster.height)
                    pen += g.advance == 0 ? g.raster.width : Int(g.advance)
                }
            }
            let fit = PreviewValues().fieldFit(slot,assets:assets)
            XCTAssertNil(fit.problem)
            XCTAssertEqual([fit.width,fit.height],[width,height])
        }
    }

    func testAnchorAndScreenBounds() throws {
        let fit = FieldFit(width:46,height:14,problem:nil)
        for panel in Display.allCases {
            var field = LiveField(enabled:true,x:30,y:10,width:66,height:20,color:5)
            for (anchor,x) in [(FieldAnchor.leading,30),(.center,40),(.trailing,50)] {
                let box = try XCTUnwrap(fit.fitted(field,on:panel,anchor:anchor))
                XCTAssertEqual([box.x,box.y,box.width,box.height,box.color],[x,10,46,14,5])
            }
            field.width = 1
            field.height = 1
            field.x = panel.width-1
            field.y = panel.height-1
            for anchor in FieldAnchor.allCases {
                let box = try XCTUnwrap(fit.fitted(field,on:panel,anchor:anchor))
                XCTAssertTrue(box.fits(panel))
                XCTAssertEqual(box.x,panel.width-46)
                XCTAssertEqual(box.y,panel.height-14)
            }
            field.x = 0
            XCTAssertEqual(fit.fitted(field,on:panel,anchor:.trailing)?.x,0)
            field.enabled = false
            XCTAssertNil(fit.fitted(field,on:panel,anchor:.center))
        }
    }

    func testBatteryRangeAndMissingGlyphs() throws {
        let assets = StudioProject().assets
        var sample = PreviewValues()
        var p = StudioPage()
        p.fields[1] = LiveField(enabled:true,x:0,y:0,width:34,height:14)
        XCTAssertTrue(try p.preview(assets,values:sample).warnings.isEmpty)
        let fit = sample.fieldFit(1,assets:assets)
        sample.battery = 100
        XCTAssertFalse(try p.preview(assets,values:sample).warnings.isEmpty)
        p.fields[1] = try XCTUnwrap(fit.fitted(p.fields[1],on:p.display,anchor:.leading))
        XCTAssertTrue(try p.preview(assets,values:sample).warnings.isEmpty)
        XCTAssertNotNil(sample.fieldFit(0,assets:assets.filter { $0.id != 55 }).problem)
        XCTAssertNil(sample.fieldFit(2,assets:assets).fitted(p.fields[1],on:.smallPortrait,anchor:.leading))
    }

    func testLabelLimits() {
        let assets = StudioProject().assets
        var values = PreviewValues()
        for label in ["","🪐",String(repeating:"A",count:17)] {
            values.label = label
            XCTAssertNotNil(values.fieldFit(3,assets:assets).problem)
        }
        values.label = "AB"
        XCTAssertEqual(values.fieldFit(3,assets:assets).width,22)
        XCTAssertNotNil(values.fieldFit(-1,assets:assets).problem)
    }
}
