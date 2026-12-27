import CoreGraphics
import Foundation
import ImageIO
import MidgarMedia
import UniformTypeIdentifiers

/// A painted region as the two files services read one from.
public struct MediaRegionMask: Sendable, Equatable {
    /// White where the picture may change and black where it may not.
    public let region: Data
    /// See-through where the picture may change.
    public let cutout: Data
}

/// Black paper a region is painted on in white. It knows nothing of screens, so the one that is looked at and the one
/// that is sent are drawn by the same hand.
public final class MediaRegionPaper {
    public let width: Int
    public let height: Int
    private let context: CGContext

    public init?(width: Int, height: Int) {
        guard width > 0, height > 0,
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return nil }
        self.width = width
        self.height = height
        self.context = context
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        clear()
    }

    private var whole: CGRect { CGRect(x: 0, y: 0, width: width, height: height) }

    public func clear() { fill(whole, isOn: false) }

    private func fill(_ rect: CGRect, isOn: Bool) {
        context.setFillColor(gray: isOn ? 1 : 0, alpha: 1)
        context.fill(rect)
    }

    public func draw(_ region: MediaRegion) {
        clear()
        for mark in region.marks { draw(mark) }
    }

    public func draw(_ mark: MediaRegion.Mark) {
        switch mark {
        case .everything(let isOn): fill(whole, isOn: isOn)
        case .cell(let index, let isOn):
            let cell = MediaRegion.cell(index)
            let rect = CGRect(
                x: cell.x * Double(width), y: cell.y * Double(height), width: cell.width * Double(width),
                height: cell.height * Double(height))
            fill(rect.integral, isOn: isOn)
        case .stroke(let stroke): draw(stroke, from: 0)
        }
    }

    /// Draws a stroke from its point `first` on, and gives the part of the paper that changed, in shares of its sides.
    @discardableResult
    public func draw(_ stroke: MediaRegion.Stroke, from first: Int) -> CGRect {
        let points = stroke.points.dropFirst(first).map { CGPoint(x: $0.x * Double(width), y: $0.y * Double(height)) }
        guard let start = points.first else { return .null }
        let thickness = CGFloat(stroke.width) * CGFloat(max(width, height))
        context.setLineWidth(thickness)
        context.setStrokeColor(gray: stroke.erases ? 0 : 1, alpha: 1)
        context.beginPath()
        context.move(to: start)
        for point in points.dropFirst() { context.addLine(to: point) }
        if points.count == 1 { context.addLine(to: start) }
        context.strokePath()
        let xs = points.map(\.x), ys = points.map(\.y)
        let left = xs.min()!, top = ys.min()!
        let touched = CGRect(x: left, y: top, width: xs.max()! - left, height: ys.max()! - top)
            .insetBy(dx: -thickness / 2 - 1, dy: -thickness / 2 - 1)
        return CGRect(
            x: touched.minX / CGFloat(width), y: touched.minY / CGFloat(height), width: touched.width / CGFloat(width),
            height: touched.height / CGFloat(height))
    }

    public func image() -> CGImage? { context.makeImage() }

    /// Whether anything on it is white enough to count.
    public var hasPaint: Bool { bytes.contains { $0 > 127 } }

    private var bytes: UnsafeBufferPointer<UInt8> {
        UnsafeBufferPointer(start: context.data?.assumingMemoryBound(to: UInt8.self), count: context.bytesPerRow * height)
    }

    /// The two files, every pixel plainly in or out: a service reads grey as whichever it likes.
    public func mask() -> MediaRegionMask? {
        var gray = [UInt8](repeating: 0, count: width * height)
        var clear = [UInt8](repeating: 0, count: width * height * 4)
        let row = context.bytesPerRow
        for y in 0..<height {
            for x in 0..<width where bytes[y * row + x] > 127 { gray[y * width + x] = 255 }
        }
        for index in gray.indices where gray[index] == 0 { clear[index * 4 + 3] = 255 }
        guard
            let region = Self.png(gray, width: width, height: height, channels: 1),
            let cutout = Self.png(clear, width: width, height: height, channels: 4)
        else { return nil }
        return MediaRegionMask(region: region, cutout: cutout)
    }

    private static func png(_ bytes: [UInt8], width: Int, height: Int, channels: Int) -> Data? {
        let alpha: CGImageAlphaInfo = channels == 1 ? .none : .premultipliedLast
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
            let image = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8 * channels, bytesPerRow: width * channels,
                space: channels == 1 ? CGColorSpaceCreateDeviceGray() : CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue), provider: provider, decode: nil, shouldInterpolate: false,
                intent: .defaultIntent)
        else { return nil }
        let data = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(file, image, nil)
        return CGImageDestinationFinalize(file) ? data as Data : nil
    }
}

extension MediaRegion {
    /// The region as files of exactly the size of the picture they are sent with. Worth a thread that is not the main one.
    public func mask(width: Int, height: Int) -> MediaRegionMask? {
        guard let paper = MediaRegionPaper(width: width, height: height) else { return nil }
        paper.draw(self)
        return paper.hasPaint ? paper.mask() : nil
    }
}
