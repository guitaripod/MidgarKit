import Foundation
import Testing
@testable import MidgarBoardUI

#if canImport(QuartzCore)
import QuartzCore

@Suite struct RouteTests {
    private let start = CGPoint(x: 340, y: 700)
    private let end = CGPoint(x: 60, y: 420)

    @Test func aFlightBeginsAndEndsWhereItShouldWithItsHeadUp() throws {
        let route = BoardRoute.flight(from: start, to: end, landing: 0.6)
        let first = try #require(route.points.first)
        let last = try #require(route.points.last)
        #expect(hypot(first.x - start.x, first.y - start.y) < 0.01)
        #expect(hypot(last.x - end.x, last.y - end.y) < 0.01)
        #expect(abs(try #require(route.angles.last)) < 0.001)
        #expect(abs(try #require(route.scales.last) - 0.6) < 0.001)
        #expect(route.points.count == route.angles.count && route.points.count == route.scales.count)
    }

    @Test func aFlightNeverSpinsAroundBetweenTwoSteps() {
        for target in [end, CGPoint(x: 340, y: 100), CGPoint(x: 500, y: 760), CGPoint(x: 345, y: 690)] {
            let angles = BoardRoute.flight(from: start, to: target).angles
            for (one, next) in zip(angles, angles.dropFirst()) {
                #expect(abs(next - one) < 1.2, "to \(target)")
            }
        }
    }
}

#if os(macOS)
import AppKit

/// Look at the PNGs `MIDGAR_SNAPSHOT_DIR` collects.
@Suite @MainActor struct ArtworkRenderTests {
    private func draw(_ size: CGSize, scale: CGFloat, dark: Bool, name: String, _ add: (CALayer) -> Void) throws {
        let width = Int(size.width * scale)
        let height = Int(size.height * scale)
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(dark ? CGColor(gray: 0.05, alpha: 1) : CGColor(gray: 0.96, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)
        let root = CALayer()
        root.frame = CGRect(origin: .zero, size: size)
        add(root)
        root.render(in: context)
        let image = try #require(context.makeImage())
        #expect(image.width == width)
        guard let path = ProcessInfo.processInfo.environment["MIDGAR_SNAPSHOT_DIR"], !path.isEmpty else {
            return
        }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        try data.write(to: directory.appendingPathComponent("\(name)-\(dark ? "dark" : "light").png"))
    }

    @Test func drawsTheLadybugAndItsLeaf() throws {
        for dark in [false, true] {
            try draw(CGSize(width: 340, height: 170), scale: 3, dark: dark, name: "meadow") { root in
                let meadow = BoardMeadow()
                meadow.paint(isDark: dark)
                meadow.fit(root.bounds.insetBy(dx: 10, dy: 10), isMirrored: false)
                root.addSublayer(meadow.layer)
            }
            try draw(CGSize(width: 340, height: 170), scale: 3, dark: dark, name: "meadow-mirrored") { root in
                let meadow = BoardMeadow()
                meadow.paint(isDark: dark)
                meadow.fit(root.bounds.insetBy(dx: 10, dy: 10), isMirrored: true)
                root.addSublayer(meadow.layer)
            }
            try draw(CGSize(width: 420, height: 160), scale: 3, dark: dark, name: "star") { root in
                for (index, side) in [CGFloat(140), 60, 34, 22].enumerated() {
                    let star = BoardStar()
                    star.fit(CGRect(x: [10, 170, 250, 300][index], y: 10, width: Int(side), height: Int(side)))
                    root.addSublayer(star.layer)
                }
            }
            try draw(CGSize(width: 420, height: 160), scale: 3, dark: dark, name: "ladybug") { root in
                for (index, side) in [CGFloat(140), 60, 28, 22].enumerated() {
                    let bug = BoardLadybug()
                    bug.paint(isDark: dark)
                    bug.fit(CGRect(x: [10, 170, 250, 300][index], y: 10, width: Int(side), height: Int(side)))
                    root.addSublayer(bug.layer)
                }
            }
        }
    }
}
#endif
#endif
