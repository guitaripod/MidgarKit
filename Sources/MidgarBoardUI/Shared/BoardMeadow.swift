#if canImport(QuartzCore)
import MidgarCore
import MidgarUI
import QuartzCore

/// The picture on the board's first screen: a leaf that sways a little and the ladybug on it.
@MainActor
final class BoardMeadow {
    static let canvas = CGRect(x: 0, y: 0, width: 300, height: 150)
    /// How far along the leaf's middle the ladybug sits.
    private static let seat: CGFloat = 0.6
    private static let bugSide: CGFloat = 84

    let layer = CALayer()
    let bug = BoardLadybug()
    private let branch = CALayer()
    private let leaf = CAGradientLayer()
    private let veins = CAShapeLayer()
    private let stem = CAShapeLayer()
    private let perch = CALayer()

    init() {
        layer.bounds = Self.canvas
        branch.bounds = Self.canvas
        branch.anchorPoint = CGPoint(x: 0, y: 0.8)
        branch.position = CGPoint(x: 0, y: Self.canvas.height * 0.8)
        layer.addSublayer(branch)
        drawLeaf()
        perch.bounds = CGRect(x: 0, y: 0, width: Self.bugSide, height: Self.bugSide)
        perch.addSublayer(bug.layer)
        perch.shadowPath = CGPath(ellipseIn: perch.bounds.insetBy(dx: 9, dy: 14), transform: nil)
        perch.shadowOpacity = 0.25
        perch.shadowRadius = 3
        perch.shadowOffset = CGSize(width: 1, height: 5)
        bug.fit(perch.bounds)
        branch.addSublayer(perch)
        rest()
        paint(isDark: false)
    }

    /// Lays the picture into `bounds`, as large as fits, looking to the left where text runs from right to left.
    func fit(_ bounds: CGRect, isMirrored: Bool) {
        let scale = min(bounds.width / Self.canvas.width, bounds.height / Self.canvas.height)
        guard scale > 0 else {
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        layer.setAffineTransform(CGAffineTransform(scaleX: isMirrored ? -scale : scale, y: scale))
        CATransaction.commit()
    }

    func paint(isDark: Bool) {
        func color(_ color: MidgarColor) -> CGColor {
            let value = color.resolved(isDark: isDark)
            return CGColor(srgbRed: value.red, green: value.green, blue: value.blue, alpha: value.alpha)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        leaf.colors = [color(BoardPalette.leaf), color(BoardPalette.leafShade)]
        veins.strokeColor = color(BoardPalette.leafVein)
        stem.strokeColor = color(BoardPalette.leafShade)
        CATransaction.commit()
        bug.paint(isDark: false)
    }

    /// The middle of the leaf, from its stem to its tip.
    private static func spine(_ time: CGFloat) -> CGPoint {
        BoardRoute.cubic(CGPoint(x: 22, y: 116), CGPoint(x: 92, y: 110), CGPoint(x: 196, y: 92), CGPoint(x: 292, y: 30), at: time)
    }

    private func drawLeaf() {
        let outline = CGMutablePath()
        outline.move(to: Self.spine(0))
        outline.addCurve(to: Self.spine(1), control1: CGPoint(x: 44, y: 14), control2: CGPoint(x: 196, y: -10))
        outline.addCurve(to: Self.spine(0), control1: CGPoint(x: 258, y: 130), control2: CGPoint(x: 112, y: 176))
        outline.closeSubpath()
        let mask = CAShapeLayer()
        mask.frame = Self.canvas
        mask.path = outline
        leaf.frame = Self.canvas
        leaf.startPoint = CGPoint(x: 0.6, y: 0)
        leaf.endPoint = CGPoint(x: 0.4, y: 1)
        leaf.mask = mask
        let stalk = CGMutablePath()
        stalk.move(to: CGPoint(x: 3, y: 128))
        stalk.addQuadCurve(to: Self.spine(0.04), control: CGPoint(x: 12, y: 118))
        stem.frame = Self.canvas
        stem.path = stalk
        stem.fillColor = nil
        stem.lineWidth = 5
        stem.lineCap = .round
        branch.addSublayer(stem)
        branch.addSublayer(leaf)

        let lines = CGMutablePath()
        lines.move(to: Self.spine(0))
        for step in 1...23 {
            lines.addLine(to: Self.spine(CGFloat(step) / 24))
        }
        for time in stride(from: CGFloat(0.16), through: 0.8, by: 0.16) {
            let root = Self.spine(time)
            let reach = 62 * (1 - abs(time - 0.45) * 1.1)
            lines.move(to: root)
            lines.addQuadCurve(to: CGPoint(x: root.x + reach * 0.95, y: root.y - reach * 0.95), control: CGPoint(x: root.x + reach * 0.35, y: root.y - reach * 0.7))
            lines.move(to: root)
            lines.addQuadCurve(to: CGPoint(x: root.x + reach * 1.15, y: root.y + reach * 0.42), control: CGPoint(x: root.x + reach * 0.5, y: root.y + reach * 0.42))
        }
        veins.frame = Self.canvas
        veins.path = lines
        veins.fillColor = nil
        veins.lineWidth = 2
        veins.lineCap = .round
        leaf.addSublayer(veins)
    }
}

// MARK: - Life

extension BoardMeadow {
    static let walkDuration: TimeInterval = 1.5
    static let hopDuration: TimeInterval = 1.6

    /// Puts the ladybug on its place.
    private func rest() {
        let route = BoardRoute.walk(along: Self.spine, from: 0, to: Self.seat)
        guard let place = route.points.last, let angle = route.angles.last else {
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        perch.position = place
        perch.setValue(angle, forKeyPath: "transform.rotation.z")
        CATransaction.commit()
    }

    /// The ladybug walks in from the stem to its place.
    func walkIn() {
        let walk = BoardRoute.walk(along: Self.spine, from: -0.12, to: Self.seat).animation(duration: Self.walkDuration)
        walk.timingFunction = CAMediaTimingFunction(name: .easeOut)
        perch.add(walk, forKey: "way")
    }

    /// The ladybug takes off, flies a small round and comes back to its place.
    func hop() {
        guard perch.animation(forKey: "way") == nil else {
            return
        }
        let seat = perch.position
        let angle = (perch.value(forKeyPath: "transform.rotation.z") as? CGFloat) ?? 0
        let steps = 40
        let round = CAKeyframeAnimation(keyPath: "position")
        let turn = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        var places: [CGPoint] = []
        var angles: [CGFloat] = []
        for step in 0...steps {
            let time = CGFloat(step) / CGFloat(steps)
            let around = 2 * CGFloat.pi * time
            places.append(CGPoint(x: seat.x + 34 * sin(around), y: seat.y - 26 * (1 - cos(around))))
            angles.append(angle + around)
        }
        round.values = places.map { place in
            #if canImport(UIKit)
            NSValue(cgPoint: place)
            #else
            NSValue(point: place)
            #endif
        }
        turn.values = angles
        let hop = CAAnimationGroup()
        hop.preferredFrameRateRange = MidgarFrameRate.motion.range()
        hop.animations = [round, turn]
        hop.duration = Self.hopDuration
        hop.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        bug.setFlying(true)
        perch.add(hop, forKey: "way")
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.hopDuration - 0.15))
            self?.bug.setFlying(false)
        }
    }

    /// Lets the leaf sway for as long as the picture is on screen, or holds it still.
    func setSwaying(_ isSwaying: Bool) {
        guard isSwaying else {
            branch.removeAnimation(forKey: "sway")
            return
        }
        guard branch.animation(forKey: "sway") == nil else {
            return
        }
        let sway = CABasicAnimation(keyPath: "transform.rotation.z")
        sway.preferredFrameRateRange = MidgarFrameRate.drift.range()
        sway.fromValue = -0.012
        sway.toValue = 0.022
        sway.duration = 3.6
        sway.autoreverses = true
        sway.repeatCount = .infinity
        sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        branch.add(sway, forKey: "sway")
    }
}
#endif
