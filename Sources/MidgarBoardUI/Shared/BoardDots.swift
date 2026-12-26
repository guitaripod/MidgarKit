#if canImport(QuartzCore)
import MidgarCore
import QuartzCore

/// Three dots that breathe while somebody writes.
@MainActor
final class BoardDots {
    static let size = CGSize(width: 34, height: 8)

    let layer = CAReplicatorLayer()
    private let dot = CALayer()

    init() {
        layer.frame = CGRect(origin: .zero, size: Self.size)
        dot.frame = CGRect(x: 0, y: 0, width: 8, height: 8)
        dot.cornerRadius = 4
        layer.addSublayer(dot)
        layer.instanceCount = 3
        layer.instanceTransform = CATransform3DMakeTranslation(13, 0, 0)
        layer.instanceDelay = 0.22
    }

    func paint(_ color: CGColor) {
        dot.backgroundColor = color
    }

    /// Lets the dots breathe, or stills them.
    func setBreathing(_ isBreathing: Bool) {
        dot.removeAllAnimations()
        guard isBreathing else {
            return
        }
        let breath = CABasicAnimation(keyPath: "opacity")
        breath.preferredFrameRateRange = MidgarFrameRate.ambient.range()
        breath.fromValue = 1
        breath.toValue = 0.25
        breath.duration = 0.66
        breath.autoreverses = true
        breath.repeatCount = .infinity
        dot.add(breath, forKey: "breath")
    }
}
#endif
