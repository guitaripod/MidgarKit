import CoreGraphics
import Foundation
@preconcurrency import Metal
import MidgarMedia

/// Portals drawn where nobody sees them, for a tool that looks at them and a check that reads their pixels.
public final class MediaPortalDarkroom {
    public let renderer: MediaPortalRenderer
    private let kit: MediaPortalKit
    private let target: MTLTexture
    private let gate = DispatchSemaphore(value: 3)
    /// The seconds the GPU worked on all of it so far.
    public private(set) var worked = 0.0
    private let lock = NSLock()

    public init?(width: Int, height: Int, kit: MediaPortalKit? = .shared) {
        guard let kit, let renderer = MediaPortalRenderer(kit: kit) else { return nil }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: MediaPortalKit.pixelFormat, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        guard let target = kit.device.makeTexture(descriptor: descriptor) else { return nil }
        self.kit = kit
        self.renderer = renderer
        self.target = target
    }

    /// Draws `frame`, waiting for the GPU only when it is more than two behind or when it is to be `read`.
    public func expose(_ frame: MediaPortalFrame, read: Bool = false) {
        guard let commands = kit.queue.makeCommandBuffer() else { return }
        gate.wait()
        renderer.encode(frame, into: target, commands: commands)
        nonisolated(unsafe) let room = self
        commands.addCompletedHandler { done in
            room.lock.withLock { room.worked += done.gpuEndTime - done.gpuStartTime }
            room.gate.signal()
        }
        commands.commit()
        if read { commands.waitUntilCompleted() }
    }

    /// The last frame's pixels, BGRA, row by row from the top.
    public func pixels() -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: target.width * target.height * 4)
        target.getBytes(
            &bytes, bytesPerRow: target.width * 4, from: MTLRegionMake2D(0, 0, target.width, target.height), mipmapLevel: 0)
        return bytes
    }

    public func image() -> CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels()) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else {
            return nil
        }
        return CGImage(
            width: target.width, height: target.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: target.width * 4,
            space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
