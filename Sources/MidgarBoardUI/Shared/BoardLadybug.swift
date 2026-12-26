#if canImport(QuartzCore)
import MidgarCore
import MidgarUI
import QuartzCore

/// The board's ladybug, seen from above with its head up. It is drawn in layers, so it is sharp at any size and can walk, wiggle its feelers, open its shell and fly.
@MainActor
final class BoardLadybug {
    /// The square the drawing lives in, before it is scaled to its place.
    static let canvas = CGRect(x: 0, y: 0, width: 100, height: 100)
    /// Where the two halves of the shell are hinged.
    private static let hinge = CGPoint(x: 50, y: 29)
    private static let openAngle: CGFloat = 0.62

    let layer = CALayer()
    private let limbs = CAShapeLayer()
    private let feelers = [CAShapeLayer(), CAShapeLayer()]
    private let head = CAShapeLayer()
    private let eyes = CAShapeLayer()
    private let pupils = CAShapeLayer()
    private let back = CAShapeLayer()
    private let wings = [CAShapeLayer(), CAShapeLayer()]
    private let shells = [CAGradientLayer(), CAGradientLayer()]
    private let spots = [CAShapeLayer(), CAShapeLayer()]
    private let shines = [CAShapeLayer(), CAShapeLayer()]

    init() {
        layer.bounds = Self.canvas
        drawLimbs()
        drawHead()
        drawBack()
        drawShells()
        paint(isDark: false)
    }

    /// Centres the ladybug in `bounds`, as large as fits.
    func fit(_ bounds: CGRect) {
        let side = min(bounds.width, bounds.height)
        guard side > 0 else {
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        layer.setAffineTransform(CGAffineTransform(scaleX: side / Self.canvas.width, y: side / Self.canvas.height))
        CATransaction.commit()
    }

    func paint(isDark: Bool) {
        func color(_ color: MidgarColor) -> CGColor {
            let value = color.resolved(isDark: isDark)
            return CGColor(srgbRed: value.red, green: value.green, blue: value.blue, alpha: value.alpha)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        limbs.strokeColor = color(BoardPalette.limb)
        feelers.forEach { $0.strokeColor = color(BoardPalette.limb) }
        head.fillColor = color(BoardPalette.head)
        eyes.fillColor = color(BoardPalette.eye)
        pupils.fillColor = color(BoardPalette.spot)
        back.fillColor = color(BoardPalette.head)
        wings.forEach { $0.fillColor = color(BoardPalette.wing) }
        shells.forEach { $0.colors = [color(BoardPalette.shell), color(BoardPalette.shellShade)] }
        spots.forEach { $0.fillColor = color(BoardPalette.spot) }
        shines.forEach { $0.fillColor = color(BoardPalette.eye.opacity(0.28)) }
        CATransaction.commit()
    }
}

// MARK: - Drawing

private extension BoardLadybug {
    func add(_ part: CALayer, to parent: CALayer? = nil) {
        part.frame = Self.canvas
        part.allowsEdgeAntialiasing = true
        (parent ?? layer).addSublayer(part)
    }

    func drawLimbs() {
        let path = CGMutablePath()
        let left: [(CGPoint, CGPoint, CGPoint)] = [
            (CGPoint(x: 26, y: 44), CGPoint(x: 14, y: 40), CGPoint(x: 8, y: 32)),
            (CGPoint(x: 20, y: 60), CGPoint(x: 9, y: 60), CGPoint(x: 3, y: 64)),
            (CGPoint(x: 26, y: 76), CGPoint(x: 15, y: 80), CGPoint(x: 11, y: 90))
        ]
        for (start, bend, end) in left {
            for mirrored in [false, true] {
                path.move(to: mirrored ? mirror(start) : start)
                path.addQuadCurve(to: mirrored ? mirror(end) : end, control: mirrored ? mirror(bend) : bend)
            }
        }
        stroke(limbs, path, width: 4.5)
        add(limbs)
    }

    func drawHead() {
        for (index, feeler) in feelers.enumerated() {
            let path = CGMutablePath()
            let points = [CGPoint(x: 43, y: 15), CGPoint(x: 40, y: 5), CGPoint(x: 31, y: 3)].map { index == 0 ? $0 : mirror($0) }
            path.move(to: points[0])
            path.addQuadCurve(to: points[2], control: points[1])
            stroke(feeler, path, width: 3.2)
            hang(feeler, at: points[0])
        }
        head.path = CGPath(ellipseIn: CGRect(x: 30, y: 9, width: 40, height: 32), transform: nil)
        add(head)
        eyes.path = circles([CGPoint(x: 39, y: 20), CGPoint(x: 61, y: 20)], radius: 5.6)
        add(eyes)
        pupils.path = circles([CGPoint(x: 40.2, y: 18.6), CGPoint(x: 59.8, y: 18.6)], radius: 2.7)
        add(pupils)
    }

    func drawBack() {
        back.path = CGPath(ellipseIn: CGRect(x: 21, y: 27, width: 58, height: 69.6), transform: nil)
        add(back)
        for (index, wing) in wings.enumerated() {
            let tilt = CGAffineTransform(translationX: 34, y: 66).rotated(by: 0.3)
            let left = CGPath(ellipseIn: CGRect(x: -13, y: -34, width: 26, height: 70), transform: [tilt])
            wing.path = index == 0 ? left : mirror(left)
            wing.opacity = 0
            hang(wing, at: Self.hinge)
        }
    }

    func drawShells() {
        for index in 0..<2 {
            let shell = shells[index]
            shell.startPoint = CGPoint(x: 0.3, y: 0.25)
            shell.endPoint = CGPoint(x: 0.72, y: 0.98)
            hang(shell, at: Self.hinge)
            let half = CAShapeLayer()
            half.path = index == 0 ? halfShell : mirror(halfShell)
            half.frame = Self.canvas
            shell.mask = half

            let left = [(CGPoint(x: 50, y: 38), 7.4), (CGPoint(x: 28.5, y: 51), 6.6), (CGPoint(x: 37.5, y: 68), 7), (CGPoint(x: 26, y: 79), 4.6)]
            let path = CGMutablePath()
            for (center, radius) in left {
                path.addPath(circles([index == 0 ? center : mirror(center)], radius: radius))
            }
            spots[index].path = path
            add(spots[index], to: shell)
        }
        let shine = CGPath(ellipseIn: CGRect(x: -3.6, y: -8, width: 7.2, height: 16), transform: [CGAffineTransform(translationX: 27, y: 38.5).rotated(by: 0.85)])
        shines[0].path = shine
        add(shines[0], to: shells[0])
    }

    /// The left half of an egg-shaped shell, a hair short of the middle so that a seam shows.
    var halfShell: CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 49.3, y: 27))
        path.addCurve(to: CGPoint(x: 13, y: 60), control1: CGPoint(x: 28, y: 26), control2: CGPoint(x: 13, y: 41))
        path.addCurve(to: CGPoint(x: 49.3, y: 97), control1: CGPoint(x: 13, y: 81), control2: CGPoint(x: 30, y: 96))
        path.closeSubpath()
        return path
    }

    func stroke(_ shape: CAShapeLayer, _ path: CGPath, width: CGFloat) {
        shape.path = path
        shape.lineWidth = width
        shape.lineCap = .round
        shape.fillColor = nil
    }

    /// Adds a part that turns around `point` instead of its middle.
    func hang(_ part: CALayer, at point: CGPoint) {
        part.bounds = Self.canvas
        part.anchorPoint = CGPoint(x: point.x / Self.canvas.width, y: point.y / Self.canvas.height)
        part.position = point
        part.allowsEdgeAntialiasing = true
        layer.addSublayer(part)
    }

    func circles(_ centers: [CGPoint], radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for center in centers {
            path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
        }
        return path
    }

    func mirror(_ point: CGPoint) -> CGPoint {
        CGPoint(x: Self.canvas.width - point.x, y: point.y)
    }

    func mirror(_ path: CGPath) -> CGPath {
        var flip = CGAffineTransform(translationX: Self.canvas.width, y: 0).scaledBy(x: -1, y: 1)
        return path.copy(using: &flip) ?? path
    }
}

// MARK: - Life

extension BoardLadybug {
    /// Opens the shell and lets the wings whir, or folds them away again.
    func setFlying(_ isFlying: Bool) {
        for (index, side) in [CGFloat(1), -1].enumerated() {
            turn(shells[index], to: isFlying ? side * Self.openAngle : 0, duration: isFlying ? 0.16 : 0.28)
            wings[index].opacity = isFlying ? 1 : 0
            guard isFlying else {
                wings[index].removeAnimation(forKey: "whir")
                continue
            }
            let whir = CABasicAnimation(keyPath: "transform.rotation.z")
            whir.preferredFrameRateRange = MidgarFrameRate.drift.range()
            whir.fromValue = side * 0.12
            whir.toValue = side * 0.55
            whir.duration = 0.045
            whir.autoreverses = true
            whir.repeatCount = .infinity
            wings[index].add(whir, forKey: "whir")
        }
    }

    /// Moves the feelers once, the way something alive does while it waits.
    func wiggle() {
        for (index, side) in [CGFloat(1), -1].enumerated() {
            let wiggle = CAKeyframeAnimation(keyPath: "transform.rotation.z")
            wiggle.preferredFrameRateRange = MidgarFrameRate.motion.range()
            wiggle.values = [0, side * 0.22, side * -0.1, side * 0.16, 0]
            wiggle.keyTimes = [0, 0.25, 0.5, 0.75, 1]
            wiggle.duration = 0.7
            wiggle.beginTime = CACurrentMediaTime() + Double(index) * 0.06
            wiggle.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            feelers[index].add(wiggle, forKey: "wiggle")
        }
    }

    private func turn(_ part: CALayer, to angle: CGFloat, duration: TimeInterval) {
        let from = part.presentation()?.value(forKeyPath: "transform.rotation.z") ?? part.value(forKeyPath: "transform.rotation.z")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        part.setValue(angle, forKeyPath: "transform.rotation.z")
        CATransaction.commit()
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.preferredFrameRateRange = MidgarFrameRate.motion.range()
        turn.fromValue = from
        turn.toValue = angle
        turn.duration = duration
        turn.timingFunction = CAMediaTimingFunction(name: .easeOut)
        part.add(turn, forKey: "turn")
    }
}
#endif
