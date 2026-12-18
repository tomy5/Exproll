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

func drawMask(_ pixels: Int) {
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.translateBy(x: 0, y: 1024)
    ctx.scaleBy(x: 1, y: -1)
    color(0x12172A).setFill()
    box(100, 100, 824, 824, 185).fill()

    // The left horn doubles as the stem of the P.
    color(0xFF503E).setFill()
    let mark = Path()
    mark.move(to: .init(x: 280, y: 210))
    mark.line(to: .init(x: 476, y: 322))
    mark.line(to: .init(x: 754, y: 210))
    mark.line(to: .init(x: 754, y: 460))
    mark.curve(to: .init(x: 427, y: 683),
               controlPoint1: .init(x: 754, y: 607),
               controlPoint2: .init(x: 646, y: 683))
    mark.line(to: .init(x: 427, y: 828))
    mark.line(to: .init(x: 280, y: 743))
    mark.close()
    mark.fill()

    color(0x12172A).setFill()
    let eye = Path()
    eye.move(to: .init(x: 427, y: 444))
    eye.line(to: .init(x: 631, y: 361))
    eye.curve(to: .init(x: 427, y: 548),
              controlPoint1: .init(x: 631, y: 502),
              controlPoint2: .init(x: 563, y: 548))
    eye.close()
    eye.fill()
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
        drawMask(n)
        let png = bitmap.representation(using: .png, properties: [:])!
        if size == 256 && scale == 1 {
            try png.write(to: URL(fileURLWithPath: "docs/icon.png"))
        }
        try png.write(to: folder.appendingPathComponent("icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
        contents.append(chunk(scale == 2 ? retina : standard, png))
    }
}
try chunk("icns", contents).write(to: URL(fileURLWithPath: "AppIcon.icns"), options: .atomic)
