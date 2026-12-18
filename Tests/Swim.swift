import AppKit

@main struct SwimTests {
    @MainActor static func main() {
        let bounds = CGRect(x: 0, y: 0, width: 900, height: 640)
        let view = FishView(frame: bounds)
        precondition(view.hitTest(.init(x: 450, y: 320)) == nil)
        var motion = SwimMotion(center: .init(x: 150, y: 150))
        for point in [CGPoint(x: 850, y: 610), .zero, .init(x: 420, y: 300)] {
            for _ in 0..<720 {
                let start = motion.center
                let arrived = motion.advance(toward: point, bounds: bounds, dt: 1.0/60, reduced: false)
                let p = motion.center
                let step = hypot(p.x - start.x, p.y - start.y)
                precondition(step <= 100.01/60)
                if !arrived { precondition(abs(step - 100.0/60) < 0.0001) }
                precondition(bounds.insetBy(dx: 21, dy: 20).contains(p))
            }
            precondition(abs(abs(motion.center.x - point.x) - 48) < 1)
            precondition((motion.center.x < point.x) == (motion.facing > 0))
        }
        motion.advance(toward: .zero, bounds: bounds, dt: 0, reduced: true)
        precondition(motion.center == CGPoint(x: 48, y: 26) && motion.tilt == 0)
        print("Swim tests passed")
    }
}
