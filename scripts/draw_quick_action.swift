import AppKit

/// Draws the ladybug of the bug board's Home Screen quick action: `swift scripts/draw_quick_action.swift` from the package's folder.
/// The Home Screen keeps only how opaque a picture is and paints it in its own colour, so spots and seams are holes and the wings are see-through.
/// The shapes are those of `BoardLadybug`, with fewer and larger spots, since the whole insect is 35 points wide here.
struct LadybugIcon {
    private static let points: CGFloat = 35
    private static let hinge = CGPoint(x: 50, y: 29)
    private static let seam: CGFloat = 3

    private let context: CGContext

    static func draw(scale: Int) -> Data? {
        let side = Int(points) * scale
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return nil
        }
        LadybugIcon(context: context).draw(side: CGFloat(side))
        guard let image = context.makeImage() else {
            return nil
        }
        let picture = NSBitmapImageRep(cgImage: image)
        picture.size = CGSize(width: points, height: points)
        return picture.representation(using: .png, properties: [:])
    }

    private func draw(side: CGFloat) {
        tilt(side: side)
        drawFeelers()
        drawWings()
        drawBody()
        drawShells()
        drawHead()
    }

    /// Turns the insect a little to the right, as if it were just taking off, and fits its open wings into the square.
    private func tilt(side: CGFloat) {
        context.translateBy(x: 0, y: side)
        context.scaleBy(x: side / 100, y: -side / 100)
        context.translateBy(x: 50, y: 50)
        context.rotate(by: 0.35)
        context.scaleBy(x: 0.76, y: 0.76)
        context.translateBy(x: -50, y: -57)
        context.setLineCap(.round)
    }

    private func drawFeelers() {
        let feeler = CGMutablePath()
        feeler.move(to: CGPoint(x: 43, y: 15))
        feeler.addQuadCurve(to: CGPoint(x: 31, y: 3), control: CGPoint(x: 40, y: 5))
        [feeler, mirror(feeler)].forEach { stroke($0, width: 5) }
    }

    private func drawWings() {
        let place = CGAffineTransform(translationX: 27, y: 68).rotated(by: 0.42)
        let wing = CGPath(ellipseIn: CGRect(x: -15, y: -36, width: 30, height: 78), transform: [place])
        for wing in [wing, mirror(wing)] {
            fill(wing, alpha: 0.32)
            stroke(wing, width: 2.5, alpha: 0.6)
        }
    }

    private func drawBody() {
        let body = CGPath(ellipseIn: CGRect(x: 33, y: 27, width: 34, height: 66), transform: nil)
        cut(body, margin: Self.seam)
        fill(body, alpha: 0.75)
        for height in [CGFloat(52), 64, 76] {
            let ring = CGMutablePath()
            ring.move(to: CGPoint(x: 37, y: height))
            ring.addQuadCurve(to: CGPoint(x: 63, y: height), control: CGPoint(x: 50, y: height + 5))
            erasing { stroke(ring, width: 3) }
        }
    }

    private func drawShells() {
        let shell = CGMutablePath()
        shell.move(to: CGPoint(x: 48.4, y: 27))
        shell.addCurve(to: CGPoint(x: 13, y: 60), control1: CGPoint(x: 28, y: 26), control2: CGPoint(x: 13, y: 41))
        shell.addCurve(to: CGPoint(x: 48.4, y: 97), control1: CGPoint(x: 13, y: 81), control2: CGPoint(x: 30, y: 96))
        shell.closeSubpath()
        let spots = CGMutablePath()
        for (x, y, radius) in [(33, 46, 7), (24, 63, 6.5), (38, 68, 7.5), (32, 84, 5)] as [(CGFloat, CGFloat, CGFloat)] {
            spots.addPath(circle(CGPoint(x: x, y: y), radius))
        }
        let opened: CGFloat = 0.78
        for (shell, spots, angle) in [(shell, spots, opened), (mirror(shell), mirror(spots), -opened)] as [(CGPath, CGPath, CGFloat)] {
            cut(turn(shell, by: angle), margin: Self.seam)
            fill(turn(shell, by: angle))
            cut(turn(spots, by: angle))
        }
    }

    private func drawHead() {
        let head = CGPath(ellipseIn: CGRect(x: 29, y: 8, width: 42, height: 33), transform: nil)
        cut(head, margin: Self.seam)
        fill(head)
        [39.5, 60.5].forEach { cut(circle(CGPoint(x: $0, y: 20), 5.5)) }
    }

    private func fill(_ path: CGPath, alpha: CGFloat = 1) {
        context.setFillColor(gray: 0, alpha: alpha)
        context.addPath(path)
        context.fillPath()
    }

    private func stroke(_ path: CGPath, width: CGFloat, alpha: CGFloat = 1) {
        context.setStrokeColor(gray: 0, alpha: alpha)
        context.setLineWidth(width)
        context.addPath(path)
        context.strokePath()
    }

    /// Takes a shape out of what is there, with a margin around it that parts it from its neighbours.
    private func cut(_ path: CGPath, margin: CGFloat = 0) {
        erasing {
            fill(path)
            if margin > 0 {
                stroke(path, width: margin * 2)
            }
        }
    }

    private func erasing(_ draw: () -> Void) {
        context.setBlendMode(.clear)
        draw()
        context.setBlendMode(.normal)
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius), transform: nil)
    }

    private func mirror(_ path: CGPath) -> CGPath {
        var flip = CGAffineTransform(translationX: 100, y: 0).scaledBy(x: -1, y: 1)
        return path.copy(using: &flip) ?? path
    }

    /// Opens a half of the shell around the point where it is hinged.
    private func turn(_ path: CGPath, by angle: CGFloat) -> CGPath {
        var turn = CGAffineTransform(translationX: Self.hinge.x, y: Self.hinge.y).rotated(by: angle).translatedBy(x: -Self.hinge.x, y: -Self.hinge.y)
        return path.copy(using: &turn) ?? path
    }
}

let folder = URL(fileURLWithPath: "Sources/MidgarBoardUI/Resources/QuickAction", isDirectory: true)
for scale in [2, 3] {
    guard let picture = LadybugIcon.draw(scale: scale) else {
        fatalError("the ladybug could not be drawn")
    }
    try picture.write(to: folder.appendingPathComponent("Ladybug@\(scale)x.png"))
}
