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

    // Mirror the two halves of the mask around a narrow central cut.
    color(0xFF503E).setFill()
    let gap: CGFloat = pixels <= 32 ? 23 : 15
    for _ in 0..<2 {
        let half = Path()
        half.move(to: .init(x: 220, y: 218))
        half.line(to: .init(x: 402, y: 342))
        half.line(to: .init(x: 512 - gap, y: 404))
        half.line(to: .init(x: 512 - gap, y: 543))
        half.line(to: .init(x: 303, y: 438))
        half.curve(to: .init(x: 420, y: 583),
                   controlPoint1: .init(x: 314, y: 516),
                   controlPoint2: .init(x: 360, y: 553))
        half.line(to: .init(x: 512 - gap, y: 622))
        half.line(to: .init(x: 512 - gap, y: 816))
        half.line(to: .init(x: 389, y: 743))
        half.line(to: .init(x: 389, y: 665))
        half.line(to: .init(x: 320, y: 626))
        half.curve(to: .init(x: 220, y: 218),
                   controlPoint1: .init(x: 223, y: 571),
                   controlPoint2: .init(x: 220, y: 455))
        half.close()
        half.fill()
        ctx.translateBy(x: 1024, y: 0)
        ctx.scaleBy(x: -1, y: 1)
    }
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
