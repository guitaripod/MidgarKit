#if canImport(QuartzCore)
import QuartzCore

/// A light in the campaign's colour that runs once around the ribbon's edge as it lands, then rests as a faint rim. The render server draws all of it: the app sets two animations and does no work per frame.
final class MidgarOfferGleam: CALayer {
    static let run: CFTimeInterval = 1.6
    private static let width: CGFloat = 1.5
    private static let rimStrength: Float = 0.42
    private let light = CAGradientLayer()
    private let rim = CALayer()
    private let edge = CAShapeLayer()

    override init() {
        super.init()
        edge.fillColor = nil
        edge.strokeColor = CGColor(gray: 0, alpha: 1)
        edge.lineWidth = Self.width
        light.type = .conic
        light.startPoint = CGPoint(x: 0.5, y: 0.5)
        light.endPoint = CGPoint(x: 0.5, y: 0)
        light.opacity = 0
        rim.opacity = Self.rimStrength
        addSublayer(rim)
        addSublayer(light)
        mask = edge
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func paint(_ color: CGColor) {
        rim.backgroundColor = color
        let clear = color.copy(alpha: 0) ?? color
        let white = CGColor(red: 1, green: 1, blue: 1, alpha: 0.95)
        light.colors = [clear, clear, color, white, clear]
        light.locations = [0, 0.55, 0.86, 0.97, 1]
    }

    /// Follows the ribbon's shape. The light is a square as wide as the ribbon's diagonal, so its corners never show while it turns.
    func fit(_ bounds: CGRect, radius: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        frame = bounds
        rim.frame = bounds
        let side = (bounds.width * bounds.width + bounds.height * bounds.height).squareRoot()
        light.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        light.position = CGPoint(x: bounds.midX, y: bounds.midY)
        edge.frame = bounds
        let inset = Self.width / 2
        let corner = max(0, min(radius, bounds.height / 2) - inset)
        edge.path = CGPath(roundedRect: bounds.insetBy(dx: inset, dy: inset), cornerWidth: corner, cornerHeight: corner, transform: nil)
        CATransaction.commit()
    }

    func play(after delay: CFTimeInterval) {
        let start = CACurrentMediaTime() + delay
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.fromValue = -Double.pi * 0.5
        turn.toValue = Double.pi * 1.5
        turn.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0, 0.2, 1)
        let glow = CAKeyframeAnimation(keyPath: "opacity")
        glow.values = [0, 1, 1, 0]
        glow.keyTimes = [0, 0.12, 0.7, 1]
        for animation in [turn, glow] {
            animation.duration = Self.run
            animation.beginTime = start
            animation.fillMode = .backwards
        }
        light.add(turn, forKey: "turn")
        light.add(glow, forKey: "glow")
    }
}
#endif
