import Foundation
#if canImport(ImageIO)
import CoreGraphics
import ImageIO
#endif

/// Makes a picture ready to be sent: small enough for the board, sharp enough to read a screenshot, and with nothing in it but what it shows. Where and when it was taken stays on the device, because the picture is drawn anew and none of its notes are copied.
public enum MidgarPictureFit {
    /// A picture as it is sent: a JPEG and how large it is.
    public struct Fitted: Sendable, Equatable {
        public let data: Data
        public let width: Int
        public let height: Int

        public init(data: Data, width: Int, height: Int) {
            self.data = data
            self.width = width
            self.height = height
        }
    }

    /// The longest side tried first, and those tried when the bytes are still too many.
    static let sides = [2_400, 1_800, 1_300, 900]
    static let qualities = [0.82, 0.65, 0.5]
    /// A little under what the service takes.
    package static let mostBytes = 2_000_000

    /// The picture read off the main thread, or nil when it is none.
    public static func prepare(_ data: Data) async -> Fitted? {
        await Task.detached(priority: .userInitiated) {
            fit(data)
        }.value
    }

    #if canImport(ImageIO)
    package static func fit(_ data: Data) -> Fitted? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            return nil
        }
        for side in sides {
            guard let image = image(from: source, side: side) else {
                return nil
            }
            for quality in qualities {
                if let bytes = jpeg(image, quality: quality), bytes.count <= mostBytes {
                    return Fitted(data: bytes, width: image.width, height: image.height)
                }
            }
        }
        return nil
    }

    /// The picture upright, no longer than `side`, in sRGB and on white where it was see-through.
    private static func image(from source: CGImageSource, side: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: side
        ]
        guard let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let canvas = CGContext(data: nil, width: small.width, height: small.height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else {
            return nil
        }
        let area = CGRect(x: 0, y: 0, width: small.width, height: small.height)
        canvas.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        canvas.fill(area)
        canvas.draw(small, in: area)
        return canvas.makeImage()
    }

    private static func jpeg(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
    #else
    package static func fit(_ data: Data) -> Fitted? {
        nil
    }
    #endif
}
