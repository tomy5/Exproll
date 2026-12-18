import SwiftUI
import AppKit

// Keep pointer updates local to the overlay, independent of the file list.
struct AnglerTrail: ViewModifier {
    @StateObject private var fish = SwimController()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activity
    let enabled: Bool

    func body(content: Content) -> some View {
        let active = enabled && activity != .inactive
        content
            .overlay {
                FishLayer(controller: fish)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .onContinuousHover { phase in
                if active, case let .active(point) = phase {
                    fish.view?.follow(point, reduceMotion: reduceMotion)
                } else {
                    fish.view?.stop()
                }
            }
            .onChange(of: active) { _, value in
                if !value { fish.view?.stop() }
            }
    }
}

@MainActor private final class SwimController: ObservableObject {
    weak var view: FishView?
}

private struct FishLayer: NSViewRepresentable {
    let controller: SwimController

    func makeNSView(context: Context) -> FishView {
        let view = FishView()
        controller.view = view
        return view
    }

    func updateNSView(_ nsView: FishView, context: Context) {}
    static func dismantleNSView(_ nsView: FishView, coordinator: ()) { nsView.stop() }
}

struct SwimMotion {
    static let speed = 100.0 // points per second
    var center: CGPoint = .zero
    var facing = 1.0
    var tilt = 0.0
    var phase = 0.0

    @discardableResult
    mutating func advance(toward point: CGPoint, bounds: CGRect, dt: Double, reduced: Bool) -> Bool {
        let dx = point.x - center.x
        if abs(dx) > 12 { facing = dx > 0 ? 1 : -1 }
        let gap = 48.0
        if point.x < gap + 24 { facing = -1 }
        if point.x > bounds.width - gap - 24 { facing = 1 }
        let x = min(bounds.width - 24, max(24, point.x - facing * gap))
        let y = min(bounds.height - 22, max(22, point.y + (point.y > bounds.height - 48 ? -26 : 26)))
        let distance = hypot(x - center.x, y - center.y)
        let step = Self.speed * dt
        phase += dt * 5
        if reduced || distance <= step {
            center = CGPoint(x: x, y: y)
            tilt = 0
            return true
        }
        tilt = min(0.38, max(-0.38, (y - center.y) / 260))
        center.x += (x - center.x) * step / distance
        center.y += (y - center.y) * step / distance
        return false
    }
}

final class FishView: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private var motion = SwimMotion()
    private var target = CGPoint.zero
    private var lastActive = 0.0
    private var lastFrame = 0.0
    private var reduced = false
    private var timer: Timer?
    private var opacity = 0.0
    private var region: CGRect {
        CGRect(x: motion.center.x - 38, y: motion.center.y - 38, width: 76, height: 76)
    }

    func follow(_ point: CGPoint, reduceMotion: Bool) {
        target = point
        reduced = reduceMotion
        lastActive = ProcessInfo.processInfo.systemUptime
        guard timer == nil else { return }
        lastFrame = lastActive
        motion = SwimMotion(center: point)
        motion.advance(toward: point, bounds: bounds, dt: 0, reduced: true)
        let clock = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { timer.invalidate(); return }
                self.tick()
            }
        }
        timer = clock
        RunLoop.main.add(clock, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        opacity = 0
        setNeedsDisplay(region)
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        guard window?.isKeyWindow == true else { stop(); return }
        let dt = now - lastFrame
        lastFrame = now
        let old = region
        let arrived = motion.advance(toward: target, bounds: bounds, dt: dt, reduced: reduced)
        if !arrived { lastActive = now }
        let idle = now - lastActive
        if idle >= 2.6 { stop(); return }
        opacity = min(1, opacity + dt * 7, (2.6 - idle) / 0.6)
        setNeedsDisplay(old.union(region))
    }

    override func draw(_ dirtyRect: NSRect) {
        guard opacity > 0, let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        let wave = reduced ? 0 : sin(motion.phase)
        ctx.setAlpha(opacity)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.translateBy(x: motion.center.x, y: motion.center.y)
        ctx.scaleBy(x: motion.facing, y: 1)
        ctx.rotate(by: motion.tilt)
        Self.paint(ctx, wave: wave)
        ctx.endTransparencyLayer()
    }

    static func paint(_ c: CGContext, wave: CGFloat) {
        let ink = NSColor(srgbRed: 0.045, green: 0.06, blue: 0.20, alpha: 1).cgColor
        let purple = NSColor(srgbRed: 0.52, green: 0.36, blue: 1, alpha: 1).cgColor
        let edge = NSColor(srgbRed: 0.72, green: 0.63, blue: 1, alpha: 1).cgColor
        let aqua = NSColor(srgbRed: 0.49, green: 0.98, blue: 1, alpha: 1).cgColor
        let lamp = NSColor(srgbRed: 1, green: 0.79, blue: 0.08, alpha: 1).cgColor
        func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: CGColor) {
            c.setFillColor(color)
            c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2*r, height: 2*r))
        }
        c.setLineCap(.round)
        c.setLineJoin(.round)
        c.setStrokeColor(edge)
        c.setLineWidth(1.6)
        c.move(to: .init(x: 0, y: -6))
        c.addCurve(to: .init(x: 13, y: -12 + wave), control1: .init(x: -1, y: -19), control2: .init(x: 12, y: -21))
        c.strokePath()

        for side: CGFloat in [-1, 1] {
            c.saveGState()
            c.scaleBy(x: side, y: 1)
            c.translateBy(x: 12, y: 5)
            c.rotate(by: wave * 0.36)
            c.setFillColor(purple)
            c.move(to: .zero)
            c.addQuadCurve(to: .init(x: 10, y: -4), control: .init(x: 5, y: -7))
            c.addQuadCurve(to: .init(x: 0, y: 6), control: .init(x: 9, y: 9))
            c.fillPath()
            c.restoreGState()
        }

        c.setLineWidth(1.1)
        c.setFillColor(ink)
        c.move(to: .init(x: -16, y: 8))
        c.addCurve(to: .init(x: 16, y: 8), control1: .init(x: -16, y: -15), control2: .init(x: 16, y: -15))
        c.addCurve(to: .init(x: -16, y: 8), control1: .init(x: 16, y: 18), control2: .init(x: -16, y: 18))
        c.drawPath(using: .fillStroke)
        for x: CGFloat in [-7, 7] {
            circle(x, -0.6, 3.7, aqua)
            circle(x + 1, -1, 2.15, ink)
            circle(x + 1.6, -2, 0.65, aqua)
        }
        c.setFillColor(purple)
        c.fillEllipse(in: CGRect(x: -11, y: 4.7, width: 22, height: 8))
        c.setFillColor(NSColor.white.cgColor)
        for x: CGFloat in [-7, 0, 7] {
            let y: CGFloat = x == 0 ? 4.7 : 5.7
            c.move(to: .init(x: x - 2, y: y))
            c.addLine(to: .init(x: x + 2, y: y))
            c.addLine(to: .init(x: x, y: y + 3.6))
            c.fillPath()
        }
        c.saveGState()
        c.setShadow(offset: .zero, blur: 5, color: lamp)
        circle(13, -12 + wave, 4, lamp)
        c.restoreGState()
        circle(12, -13 + wave, 1.4, NSColor.white.cgColor)
    }
}
