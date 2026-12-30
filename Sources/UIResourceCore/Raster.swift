import Foundation

public struct RGBA: Equatable, Sendable {
    public var r, g, b, a: UInt8
    public init(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8 = 255) { self.r=r; self.g=g; self.b=b; self.a=a }
    public static let clear = RGBA(0,0,0,0), white = RGBA(255,255,255), black = RGBA(0,0,0), green = RGBA(72,220,145), red = RGBA(255,87,95), blue = RGBA(94,158,255), gray = RGBA(90,100,115)
}
public struct Raster: Sendable {
    public let width, height: Int
    public private(set) var bytes: [UInt8]
    public init(_ w: Int, _ h: Int, background: RGBA = .clear) {
        precondition((1...1024).contains(w) && (1...1024).contains(h))
        width=w; height=h; bytes=Array(repeating:0,count:w*h*4)
        if background != .clear { fill(0,0,w,h,background) }
    }
    public init?(width: Int, height: Int, rgba: [UInt8]) {
        guard (1...1024).contains(width), (1...1024).contains(height), rgba.count == width*height*4 else { return nil }
        self.width=width; self.height=height; self.bytes=rgba
    }
    public mutating func pixel(_ x: Int, _ y: Int, _ c: RGBA) {
        guard x>=0,y>=0,x<width,y<height else{return}; let i=(y*width+x)*4
        bytes[i]=c.r;bytes[i+1]=c.g;bytes[i+2]=c.b;bytes[i+3]=c.a
    }
    public func pixel(_ x: Int, _ y: Int) -> RGBA { let i=(y*width+x)*4; return RGBA(bytes[i],bytes[i+1],bytes[i+2],bytes[i+3]) }
    public mutating func fill(_ x: Int,_ y: Int,_ w: Int,_ h: Int,_ c: RGBA) {
        let x0=max(0,x),y0=max(0,y),x1=min(width,x+w),y1=min(height,y+h); guard x0<x1,y0<y1 else{return}
        for yy in y0..<y1 { for xx in x0..<x1 { pixel(xx,yy,c) } }
    }
    public mutating func line(_ x0:Int,_ y0:Int,_ x1:Int,_ y1:Int,_ c:RGBA,_ t:Int=1) {
        var x=x0,y=y0; let dx=abs(x1-x0),dy = -abs(y1-y0),sx=x0<x1 ? 1 : -1,sy=y0<y1 ? 1 : -1; var e=dx+dy
        while true { fill(x-t/2,y-t/2,t,t,c); if x==x1 && y==y1 { break }; let e2=2*e; if e2>=dy { e+=dy;x+=sx }; if e2<=dx {e+=dx;y+=sy} }
    }
    public mutating func rect(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ c:RGBA,_ t:Int=1) { fill(x,y,w,t,c);fill(x,y+h-t,w,t,c);fill(x,y,t,h,c);fill(x+w-t,y,t,h,c) }
    public mutating func circle(_ x:Int,_ y:Int,_ r:Int,_ c:RGBA,_ t:Int=2,filled:Bool=false) {
        guard r>0 else{return}; let inner=max(0,r-t)
        for yy in -r...r { for xx in -r...r { let d=xx*xx+yy*yy; if d<=r*r && (filled || d>=inner*inner) { pixel(x+xx,y+yy,c) } } }
    }
    public mutating func arc(_ x:Int,_ y:Int,_ r:Int,_ start:Double,_ end:Double,_ c:RGBA,_ t:Int=2) {
        let n=max(1,Int(abs(end-start)*Double(r)/25)); var old:(Int,Int)?
        for i in 0...n { let a=(start+(end-start)*Double(i)/Double(n))*Double.pi/180; let p=(x+Int((Double(r)*cos(a)).rounded()),y+Int((Double(r)*sin(a)).rounded())); if let o=old {line(o.0,o.1,p.0,p.1,c,t)};old=p }
    }
    public mutating func poly(_ points:[(Int,Int)],_ c:RGBA,_ t:Int=2) { guard points.count>1 else{return}; for i in 1..<points.count { line(points[i-1].0,points[i-1].1,points[i].0,points[i].1,c,t) } }
    public mutating func blit(_ src:Raster,_ x:Int,_ y:Int,_ tint:RGBA?=nil) {
        for yy in 0..<src.height { for xx in 0..<src.width { let p=src.pixel(xx,yy); guard p.a>0 else{continue}; let q=tint.map{RGBA($0.r,$0.g,$0.b,p.a)} ?? p; let tx=x+xx,ty=y+yy; guard tx>=0,ty>=0,tx<width,ty<height else{continue}; if q.a==255 {pixel(tx,ty,q)} else { let d=pixel(tx,ty);let a=Int(q.a),da=Int(d.a),oa=a+(da*(255-a)+127)/255;func mix(_ s:UInt8,_ v:UInt8)->UInt8{UInt8(min(255,(Int(s)*a+Int(v)*da*(255-a)/255)/max(1,oa)))};pixel(tx,ty,RGBA(mix(q.r,d.r),mix(q.g,d.g),mix(q.b,d.b),UInt8(oa))) } } }
    }
    public func resized(_ w:Int,_ h:Int)->Raster { var out=Raster(w,h);for y in 0..<h {for x in 0..<w {out.pixel(x,y,pixel(x*width/w,y*height/h))}};return out }
    public mutating func text(_ text:String,_ x:Int,_ y:Int,_ scale:Int,_ c:RGBA) { var cursor=x; for ch in text { let glyph=PixelFont.glyph(ch).resized(5*scale,7*scale);blit(glyph,cursor,y,c);cursor+=6*scale } }
    public mutating func centered(_ text:String,_ y:Int,_ scale:Int,_ c:RGBA) { self.text(text,(width-text.count*6*scale+scale)/2,y,scale,c) }
}
