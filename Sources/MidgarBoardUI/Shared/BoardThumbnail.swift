import Foundation
import ImageIO
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Makes small copies of pictures away from the main thread, without unpacking all of a large one.
enum BoardThumbnail {
    #if canImport(UIKit)
    static func make(_ data: Data, points: CGFloat, scale: CGFloat) async -> UIImage? {
        await draw(data, pixels: Int(points * scale)).map { UIImage(cgImage: $0, scale: scale, orientation: .up) }
    }
    #elseif canImport(AppKit)
    static func make(_ data: Data, points: CGFloat, scale: CGFloat) async -> NSImage? {
        await draw(data, pixels: Int(points * scale)).map { image in
            NSImage(cgImage: image, size: CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale))
        }
    }
    #endif

    private static func draw(_ data: Data, pixels: Int) async -> CGImage? {
        await Task.detached(priority: .userInitiated) {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: pixels
            ]
            return CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, options as CFDictionary) }
        }.value
    }
}
