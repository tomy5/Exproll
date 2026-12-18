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

func drawPool(_ pixels: Int) {
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.translateBy(x: 0, y: 1024)
    ctx.scaleBy(x: 1, y: -1)
    func gradient(_ shape: Path, _ start: Int, _ end: Int) {
        NSGradient(starting: color(start), ending: color(end))!.draw(in: shape, angle: 90)
    }
    gradient(box(100, 100, 824, 824, 185), 0x152F5C, 0x081431)

    let folder = Path()
    folder.move(to: .init(x: 183, y: 630))
    folder.line(to: .init(x: 183, y: 325))
    folder.curve(to: .init(x: 250, y: 258), controlPoint1: .init(x: 183, y: 283), controlPoint2: .init(x: 208, y: 258))
    folder.line(to: .init(x: 385, y: 258))
    folder.curve(to: .init(x: 545, y: 329), controlPoint1: .init(x: 448, y: 258), controlPoint2: .init(x: 462, y: 329))
    folder.line(to: .init(x: 774, y: 329))
    folder.curve(to: .init(x: 841, y: 396), controlPoint1: .init(x: 816, y: 329), controlPoint2: .init(x: 841, y: 354))
    folder.line(to: .init(x: 841, y: 630))
    folder.close()
    gradient(folder, 0x65EEFF, 0x019DEB)

    let pool = box(183, 369, 658, 405, 67)
    gradient(pool, 0x0C93F8, 0x1652DE)
    pool.addClip()

    // A high elbow and a bent recovery arm above the waterline.
    color(0xFFFFFF).setFill()
    let swimmer = Path()
    swimmer.move(to: .init(x: 233, y: 663))
    swimmer.line(to: .init(x: 442, y: 548))
    swimmer.line(to: .init(x: 374, y: 509))
    swimmer.curve(to: .init(x: 382, y: 449), controlPoint1: .init(x: 346, y: 492), controlPoint2: .init(x: 351, y: 459))
    swimmer.line(to: .init(x: 536, y: 403))
    swimmer.curve(to: .init(x: 552, y: 453), controlPoint1: .init(x: 571, y: 393), controlPoint2: .init(x: 583, y: 442))
    swimmer.line(to: .init(x: 464, y: 482))
    swimmer.line(to: .init(x: 646, y: 587))
    swimmer.line(to: .init(x: 767, y: 553))
    swimmer.curve(to: .init(x: 784, y: 607), controlPoint1: .init(x: 804, y: 543), controlPoint2: .init(x: 818, y: 595))
    swimmer.line(to: .init(x: 606, y: 688))
    swimmer.line(to: .init(x: 233, y: 688))
    swimmer.close()
    swimmer.fill()
    Path(ovalIn: NSRect(x: 590, y: 421, width: 122, height: 122)).fill()

    func wave(_ y: CGFloat) -> Path {
        let path = Path()
        path.move(to: .init(x: 183, y: y))
        for i in 0..<4 {
            let x = 183 + CGFloat(i) * 164.5
            let dy: CGFloat = i.isMultiple(of: 2) ? -38 : 38
            path.curve(to: .init(x: x + 164.5, y: y),
                       controlPoint1: .init(x: x + 54, y: y + dy),
                       controlPoint2: .init(x: x + 110.5, y: y + dy))
        }
        path.line(to: .init(x: 841, y: 800))
        path.line(to: .init(x: 183, y: 800))
        path.close()
        return path
    }
    gradient(wave(611), 0x044EC5, 0x0533A9)
    gradient(wave(655), 0x5FF5FF, 0x00B7EA)
    if pixels > 24 { gradient(wave(728), 0x128EFF, 0x0960EC) }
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
        drawPool(n)
        let png = bitmap.representation(using: .png, properties: [:])!
        if size == 256 && scale == 1 {
            try png.write(to: URL(fileURLWithPath: "docs/icon.png"))
        }
        try png.write(to: folder.appendingPathComponent("icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
        contents.append(chunk(scale == 2 ? retina : standard, png))
    }
}
try chunk("icns", contents).write(to: URL(fileURLWithPath: "AppIcon.icns"), options: .atomic)
