#if canImport(Metal) && canImport(QuartzCore)
import CoreGraphics
import Foundation
import Metal
import simd

extension MidgarHeroRenderer {
    /// One frame of a hero as an image with premultiplied alpha, for a platform that shows the hero as a still
    /// picture, for a test and for a person to look at.
    public func snapshot(
        _ frame: MidgarHeroFrame, look: MidgarHeroLook, pictures: [MidgarHeroPicture], placement: MidgarHeroPlacement,
        onDark: Bool, energy: Double = 0, pixelsPerPoint: Double = 3, width: Int, height: Int
    ) -> CGImage? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: pixelFormat, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        guard let target = device.makeTexture(descriptor: descriptor),
              let buffer = encode(
                  frame, look: look, pictures: pictures, placement: placement, onDark: onDark, energy: energy,
                  tilt: SIMD2(0, 0), pixelsPerPoint: pixelsPerPoint, to: target
              )
        else { return nil }
        buffer.commit()
        buffer.waitUntilCompleted()
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        target.getBytes(&pixels, bytesPerRow: bytesPerRow, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        let layout = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(pixels) as CFData)
        else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bytesPerRow, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: layout), provider: provider, decode: nil, shouldInterpolate: true,
            intent: .defaultIntent
        )
    }
}
#endif
