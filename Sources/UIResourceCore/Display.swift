import Foundation

public enum Display: String, Codable, Sendable, CaseIterable {
    case smartLock, smallPortrait, smallLandscape, portrait, landscape
    public var dimensions: (Int,Int) {
        switch self {
        case .smartLock: return (240,240)
        case .smallPortrait: return (128,160)
        case .smallLandscape: return (160,128)
        case .portrait: return (240,320)
        case .landscape: return (320,240)
        }
    }
    public var width: Int { dimensions.0 }
    public var height: Int { dimensions.1 }
    public var frameBytes: Int { width*height*2 }
    public var label: String { "\(width) × \(height)" }
    public var header: String {
        """
        #ifndef UI_DISPLAY_H
        #define UI_DISPLAY_H
        #define UI_SCREEN_W \(width)
        #define UI_SCREEN_H \(height)
        #endif

        """
    }
}

public extension StudioPage {
    func fitted(to target:Display) -> StudioPage {
        if target == display { return self }
        var result = StudioPage(display:target)
        let old = display
        let k = min(Double(target.width)/Double(old.width),Double(target.height)/Double(old.height))
        func scale(_ v:Int) -> Int { Int((Double(v)*k).rounded()) }
        let w = scale(old.width),h = scale(old.height)
        let dx = (target.width-w)/2,dy = (target.height-h)/2
        result.background = background
        result.themeOptions = themeOptions
        result.showInk = showInk
        result.layers = layers.map { source in
            var item = source
            if source.text != nil && source.text?.originalWidth == nil {
                item.text?.originalWidth = source.width
                item.text?.originalHeight = source.height
            }
            item.width = max(1,scale(source.width))
            item.height = max(1,scale(source.height))
            item.move(toX:dx+scale(source.x),y:dy+scale(source.y),display:target)
            return item
        }
        // Text keeps its pixel dimensions; scaling it would clip non-scalable glyphs.
        result.fields = fields.map { field in
            var f = field
            f.width = min(target.width,field.width)
            f.height = min(target.height,field.height)
            f.x = max(0,min(target.width-f.width,dx+scale(field.x+field.width/2)-f.width/2))
            f.y = max(0,min(target.height-f.height,dy+scale(field.y+field.height/2)-f.height/2))
            return f
        }
        result.scaleInk(from:self,width:w,height:h,dx:dx,dy:dy)
        return result
    }
}
