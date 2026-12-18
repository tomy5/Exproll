// Run from the project root with swift Tools/Icon.swift
import AppKit

func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    func channel(_ shift: Int) -> CGFloat { CGFloat((hex >> shift) & 255) / 255 }
    return NSColor(srgbRed: channel(16), green: channel(8), blue: channel(0), alpha: alpha)
}

typealias Path = NSBezierPath
func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
    Path(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
}

func shape(_ data: String) -> Path {
    let p=Path()
    var a=data.split(separator:" ").makeIterator()
    func pt(_ x:Substring?=nil)->NSPoint { NSPoint(x:Double(x ?? a.next()!)!, y:Double(a.next()!)!) }
    p.move(to:pt())
    while let token=a.next() {
        if token=="C" { let u=pt(),v=pt(),w=pt(); p.curve(to:w,controlPoint1:u,controlPoint2:v) }
        else { p.line(to:pt(token)) }
    }
    return p
}
func dot(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat)->Path {
    Path(ovalIn:NSRect(x:x-r,y:y-r,width:2*r,height:2*r))
}
func fill(_ p:Path,_ c:Int,_ end:Int?=nil,_ angle:CGFloat=90) {
    p.close()
    if let end {NSGradient(starting:color(c),ending:color(end))!.draw(in:p,angle:angle)}
    else {color(c).setFill();p.fill()}
}
func line(_ data:String,_ width:CGFloat,_ c:Int) {
    let p=shape(data)
    p.lineWidth=width;p.lineCapStyle = .round;p.lineJoinStyle = .round;color(c).setStroke();p.stroke()
}
func folderOutline()->Path {
    shape("167 716 167 318 C 167 269 200 238 248 238 381 238 C 439 238 452 312 524 312 771 312 C 825 312 857 349 857 397 857 716 C 857 770 821 805 768 805 256 805 C 202 805 167 770 167 716")
}
func drawAngler(_ pixels:Int) {
    let ctx=NSGraphicsContext.current!.cgContext
    ctx.saveGState()
    defer { ctx.restoreGState() }
    ctx.translateBy(x:0,y:1024);ctx.scaleBy(x:1,y:-1)
    let ink=0x081736, small=pixels<=32
    let tile=box(100,100,824,824,185)
    func light(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat) {
        if !small {
            NSGradient(starting:color(0xFFC52F,0.44),ending:color(0xFFBE19,0))!.draw(in:dot(x,y,r*2.15),relativeCenterPosition:.zero)
        }
        fill(dot(x,y,small ? r+7:r),0xFFF891,0xFFB214)
        if pixels>=64 {fill(dot(x-r*0.23,y-r*0.28,r*0.25),0xFFFFDD)}
    }
    fill(tile,0x392769,0x100D30)
    fill(folderOutline(),0xCAA8FF,0x7848FF)
    fill(box(167,351,690,454,83),0x8D6CFF,0x5134D0)
    line("512 507 C 482 329 671 234 697 367",small ? 36:26,ink)
    for side in [0,1] {
        ctx.saveGState()
        if side==1 {ctx.translateBy(x:1024,y:0);ctx.scaleBy(x:-1,y:1)}
        fill(shape("368 603 C 291 536 219 532 197 551 229 585 198 671 256 692 330 679"),0x251558)
        ctx.restoreGState()
    }
    fill(shape("274 655 C 274 543 360 421 512 421 C 664 421 750 543 750 655 C 750 734 668 768 512 768 C 356 768 274 734 274 655"),0x172056,0x080C2C)
    for x:CGFloat in [402,622] {
        fill(dot(x,541,46),0xFFFFFF)
    }
    fill(shape("332 662 C 382 584 642 584 692 662 C 637 759 387 759 332 662"),0xAC8BFF,0x704BFF)
    for x:CGFloat in [396,512,628] {
        let y:CGFloat=x==512 ? 604:620
        let p=Path();p.move(to:.init(x:x-29,y:y));p.line(to:.init(x:x+29,y:y));p.line(to:.init(x:x,y:y+49));fill(p,0xFFF6F0)
    }
    light(698,359,56)
}

let output = ".build/AppIcon"
let folder = URL(fileURLWithPath: output + ".iconset", isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
func chunk(_ type: String, _ payload: Data) -> Data {
    var length = UInt32(payload.count + 8).bigEndian
    return Data(type.utf8) + withUnsafeBytes(of: &length) { Data($0) } + payload
}
var contents = Data()
for (size, standard, retina) in [(16,"icp4","ic11"), (32,"icp5","ic12"), (128,"ic07","ic13"), (256,"ic08","ic14"), (512,"ic09","ic10")] {
    for scale in [1, 2] {
        let n = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(n)/1024, y: CGFloat(n)/1024)
        drawAngler(n)
        let png = bitmap.representation(using: .png, properties: [:])!
        if size == 256 && scale == 1 {
            try png.write(to: URL(fileURLWithPath: "docs/icon.png"))
        }
        try png.write(to: folder.appendingPathComponent("icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
        contents.append(chunk(scale == 2 ? retina : standard, png))
    }
}
try chunk("icns", contents).write(to: URL(fileURLWithPath: "AppIcon.icns"), options: .atomic)
