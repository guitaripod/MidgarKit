#if canImport(QuartzCore)
import MidgarUI
import QuartzCore

/// The star on the rating's card, a friend of the ladybug beside it: gold, round at its points, with the same eyes. It is drawn in layers, so it is sharp at any size.
@MainActor
final class BoardStar {
    /// The square the drawing lives in, before it is scaled to its place.
    static let canvas = CGRect(x: 0, y: 0, width: 100, height: 100)
    private static let center = CGPoint(x: 50, y: 54)

    let layer = CALayer()
    private let body = CAGradientLayer()
    private let shine = CAShapeLayer()
    private let eyes = CAShapeLayer()
    private let glints = CAShapeLayer()

    init() {
        layer.bounds = Self.canvas
        let outline = CAShapeLayer()
        outline.path = Self.star(outer: 59, inner: 33, rounding: 10)
        outline.frame = Self.canvas
        body.startPoint = CGPoint(x: 0.3, y: 0.05)
        body.endPoint = CGPoint(x: 0.7, y: 0.95)
        body.mask = outline
        shine.path = CGPath(ellipseIn: CGRect(x: -3.2, y: -7.5, width: 6.4, height: 15), transform: [CGAffineTransform(translationX: 40.5, y: 23).rotated(by: 0.4)])
        eyes.path = Self.circles([CGPoint(x: 39.5, y: 53), CGPoint(x: 60.5, y: 53)], radius: 5.6)
        glints.path = Self.circles([CGPoint(x: 41.2, y: 51), CGPoint(x: 62.2, y: 51)], radius: 1.9)
        for part in [body, shine, eyes, glints] {
            part.frame = Self.canvas
            part.allowsEdgeAntialiasing = true
            layer.addSublayer(part)
        }
        paint()
    }

    /// Centres the star in `bounds`, as large as fits.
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

    /// The star shines alike by day and by night.
    private func paint() {
        func color(_ color: MidgarColor) -> CGColor {
            CGColor(srgbRed: color.light.red, green: color.light.green, blue: color.light.blue, alpha: color.light.alpha)
        }
        body.colors = [color(BoardPalette.gold), color(BoardPalette.goldShade)]
        shine.fillColor = color(BoardPalette.eye.opacity(0.55))
        eyes.fillColor = color(BoardPalette.spot)
        glints.fillColor = color(BoardPalette.eye)
    }

    /// Five points up, each corner rounded by `rounding`.
    private static func star(outer: CGFloat, inner: CGFloat, rounding: CGFloat) -> CGPath {
        let corners = (0..<10).map { index -> CGPoint in
            let angle = CGFloat(index) * .pi / 5 - .pi / 2
            let reach = index.isMultiple(of: 2) ? outer : inner
            return CGPoint(x: center.x + reach * cos(angle), y: center.y + reach * sin(angle))
        }
        let path = CGMutablePath()
        path.move(to: CGPoint(x: (corners[9].x + corners[0].x) / 2, y: (corners[9].y + corners[0].y) / 2))
        for (index, corner) in corners.enumerated() {
            path.addArc(tangent1End: corner, tangent2End: corners[(index + 1) % 10], radius: index.isMultiple(of: 2) ? rounding : rounding / 2)
        }
        path.closeSubpath()
        return path
    }

    private static func circles(_ centers: [CGPoint], radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for center in centers {
            path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
        }
        return path
    }
}
#endif
