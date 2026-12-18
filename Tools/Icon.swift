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

func paint(_ path: Path, _ colors: [Int], angle: CGFloat = 90) {
    NSGradient(colors: colors.map { color($0) })!.draw(in: path, angle: angle)
}

func drawMask(_ pixels: Int) {
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.translateBy(x: 0, y: 1024)
    ctx.scaleBy(x: 1, y: -1)
    paint(box(100,100,824,824,185), [0x382035,0x1B101E,0x0C0914],angle:75)
    func shape(_ points: [CGFloat], _ colors: [Int], _ angle: CGFloat = 90) {
        let p = Path()
        p.move(to: .init(x:points[0], y:points[1]))
        for i in stride(from: 2, to:points.count, by:6) {
            p.curve(to:.init(x:points[i+4],y:points[i+5]),controlPoint1:.init(x:points[i],y:points[i+1]),controlPoint2:.init(x:points[i+2],y:points[i+3]))
        }
        p.close()
        if colors.count == 1 {color(colors[0]).setFill();p.fill()} else {paint(p,colors,angle:angle)}
    }
    func pair(_ draw: () -> Void) {
        draw()
        ctx.saveGState()
        ctx.translateBy(x:1024,y:0)
        ctx.scaleBy(x:-1,y:1)
        draw()
        ctx.restoreGState()
    }
    func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ colors: [Int]) {
        let p = Path(ovalIn: NSRect(x: x-w/2, y: y-h/2, width: w, height: h))
        if colors.count == 1 { color(colors[0]).setFill(); p.fill() }
        else { paint(p, colors) }
    }

    let ink = [0x2D1020]
    pair {
        shape([300,516, 236,514,204,480,176,468, 165,558,212,619,288,618],
              [0xFF8053,0xD81231])
        shape([261,536, 231,535,220,524,207,517, 212,549,223,571,260,580],
              [0x980D30])
    }
    shape([512,271, 330,271,238,377,244,536, 222,636,273,688,347,729,
           384,785,429,817,512,820, 595,817,640,785,677,729,
           751,688,802,636,780,536, 786,377,694,271,512,271],
          [0xFF8850,0xFF4934,0xF52735,0xB90B35],78)
    pair {
        // Short curved horns and raised ridges above the eyes.
        shape([277,364, 250,323,239,235,251,198, 255,181,267,184,277,200,
               310,252,378,271,401,315, 414,355,312,404,277,364],
              [0xFFF4BF,0xFFC452,0xD46817],36)
        shape([293,466, 302,420,366,401,414,440, 440,460,454,467,471,467,
               459,500,428,482,399,466, 352,440,325,454,293,466],ink)
        oval(384,561,136,145,[0xFFCC57,0xFFEFAB])
        oval(391,557,111,127,[0x200F22,0x441529])
        oval(373,528,35,36,[0xFFFDF3])
        if pixels >= 64 {
            oval(414,583,15,15,[0xFFB181])
            shape([322,405, 350,377,394,385,418,411, 380,393,348,395,322,405],[0xFFAC6F])
        }
        oval(317,644,76,32,[0xFF826D])
    }
    shape([512,540, 501,565,477,575,477,590, 490,611,534,611,547,590,
           547,575,523,565,512,540],[0xFB3727,0xFF9550,0xDE1422])
    pair {
        shape([459,595, 466,578,486,596,496,609, 480,605,462,614,459,595],[0x84112B])
    }
    shape([402,645, 456,658,478,634,512,644, 546,634,568,658,622,645,
           608,715,565,760,512,760, 459,760,416,715,402,645],ink)
    shape([456,736, 478,699,546,699,568,736, 536,763,488,763,456,736],
          [0xFF5371,0xFF8C80])
    pair {
        shape([412,647, 426,649,451,648,469,646, 466,663,457,685,448,694,
               437,701,418,667,412,647],[0xFFE6A8,0xFFFFF3])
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
