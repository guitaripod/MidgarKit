#if canImport(Metal) && canImport(QuartzCore)
import CoreGraphics
import Foundation
import Metal
import MidgarCore
import QuartzCore

/// The layout `Ring.metal` reads.
struct MidgarRingUniforms {
    typealias Palette = (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)

    var palette: Palette
    var size: SIMD2<Float>
    var time: Float
    var strands: Float
    var beat: Float
    var hairs: Float
    var segments: Float
    var lift: Float = 0.03
    var fade: Float
    var spare = SIMD3<Float>()
}

/// Draws the ring: a body of dark glass, hairs of light wound around it, motes, two blurs for the glow and a film curve over all of it. Each picture is worked out from its frame alone.
///
/// Safe to share between threads as the hero's renderer is: the pipelines never change, and the textures are touched by the drawing thread only.
final class MidgarRingRenderer: @unchecked Sendable {
    enum Failure: Error {
        case noCommandQueue
        case noTexture
    }

    /// How finely a ring is drawn.
    enum Detail: Sendable {
        case page
        case ambient

        var hairs: Float { self == .page ? 26 : 14 }
        var segments: Float { self == .page ? 300 : 160 }
        var motes: Int { self == .page ? 220 : 60 }
        /// The most pixels of the ring itself along the view's height. Past it the ring is drawn smaller and the glow hides it.
        var tallest: Double { self == .page ? 1_400 : 420 }
    }

    private struct Pipelines {
        let core, hair, mote, blur, screen: MTLRenderPipelineState
        let solid, glass: MTLDepthStencilState
    }

    private struct Canvas {
        let scene, depth: MTLTexture
        let halves: [MTLTexture]
    }

    private static let format = MTLPixelFormat.rg11b10Float
    private static let lock = NSLock()
    /// Guarded by `lock`: compiled once for each device and pixel format, since every ring in the process draws with the same ones.
    nonisolated(unsafe) private static var made: [String: Pipelines] = [:]

    let device: MTLDevice
    let pixelFormat: MTLPixelFormat
    let detail: Detail
    private let queue: MTLCommandQueue
    private let pipelines: Pipelines
    private var canvas: Canvas?

    init(device: MTLDevice, pixelFormat: MTLPixelFormat, detail: Detail) throws {
        guard let queue = device.makeCommandQueue() else {
            throw Failure.noCommandQueue
        }
        self.device = device
        self.pixelFormat = pixelFormat
        self.detail = detail
        self.queue = queue
        pipelines = try Self.pipelines(device, pixelFormat)
    }

    private static func pipelines(_ device: MTLDevice, _ pixelFormat: MTLPixelFormat) throws -> Pipelines {
        let key = "\(device.registryID)-\(pixelFormat.rawValue)"
        return try lock.withLock {
            if let known = made[key] { return known }
            let library = try device.makeDefaultLibrary(bundle: .module)
            func pipeline(_ vertex: String, _ fragment: String, adds: Bool = false, isDeep: Bool = false, to format: MTLPixelFormat = MidgarRingRenderer.format) throws -> MTLRenderPipelineState {
                let descriptor = MTLRenderPipelineDescriptor()
                descriptor.label = fragment
                descriptor.vertexFunction = library.makeFunction(name: vertex)
                descriptor.fragmentFunction = library.makeFunction(name: fragment)
                let target = descriptor.colorAttachments[0]
                target?.pixelFormat = format
                target?.isBlendingEnabled = adds
                target?.destinationRGBBlendFactor = .one
                target?.destinationAlphaBlendFactor = .one
                if isDeep { descriptor.depthAttachmentPixelFormat = .depth32Float }
                return try device.makeRenderPipelineState(descriptor: descriptor)
            }
            func depth(writes: Bool) throws -> MTLDepthStencilState {
                let descriptor = MTLDepthStencilDescriptor()
                descriptor.depthCompareFunction = .less
                descriptor.isDepthWriteEnabled = writes
                guard let state = device.makeDepthStencilState(descriptor: descriptor) else { throw Failure.noTexture }
                return state
            }
            let pipelines = try Pipelines(
                core: pipeline("ring_core_vertex", "ring_core_fragment", isDeep: true),
                hair: pipeline("ring_hair_vertex", "ring_hair_fragment", adds: true, isDeep: true),
                mote: pipeline("ring_mote_vertex", "ring_mote_fragment", adds: true, isDeep: true),
                blur: pipeline("ring_screen_vertex", "ring_blur_fragment"),
                screen: pipeline("ring_screen_vertex", "ring_screen_fragment", to: pixelFormat),
                solid: depth(writes: true), glass: depth(writes: false)
            )
            made[key] = pipelines
            return pipelines
        }
    }

    /// Encodes one picture into a command buffer of its own, which the caller presents or waits for.
    func encode(_ frame: MidgarRingFrame, to target: MTLTexture) -> MTLCommandBuffer? {
        guard let canvas = canvas(for: target), let buffer = queue.makeCommandBuffer() else {
            return nil
        }
        var uniforms = uniforms(frame, canvas)
        drawRing(&uniforms, on: canvas, into: buffer)
        drawGlow(of: canvas, into: buffer)
        fill(target, with: pipelines.screen, in: buffer) {
            $0.setFragmentBytes(&uniforms, length: MemoryLayout<MidgarRingUniforms>.stride, index: 0)
            $0.setFragmentTextures([canvas.scene, canvas.halves[1], canvas.halves[3]], range: 0..<3)
        }
        return buffer
    }

    private func uniforms(_ frame: MidgarRingFrame, _ canvas: Canvas) -> MidgarRingUniforms {
        let colours = frame.palette + Array(repeating: SIMD4(1, 1, 1, 1), count: max(0, MidgarRingLook.mostStrands - frame.palette.count))
        return MidgarRingUniforms(
            palette: (colours[0], colours[1], colours[2], colours[3], colours[4], colours[5], colours[6], colours[7]),
            size: SIMD2(Float(canvas.scene.width), Float(canvas.scene.height)),
            time: Float(frame.phase), strands: Float(min(max(frame.strands, 1), Double(MidgarRingLook.mostStrands))), beat: Float(frame.beat),
            hairs: detail.hairs, segments: detail.segments, fade: Float(frame.fade)
        )
    }

    private func drawRing(_ uniforms: inout MidgarRingUniforms, on canvas: Canvas, into buffer: MTLCommandBuffer) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = canvas.scene
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = canvas.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else {
            return
        }
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<MidgarRingUniforms>.stride, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<MidgarRingUniforms>.stride, index: 0)
        encoder.setRenderPipelineState(pipelines.core)
        encoder.setDepthStencilState(pipelines.solid)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 282, instanceCount: 28)
        encoder.setDepthStencilState(pipelines.glass)
        encoder.setRenderPipelineState(pipelines.hair)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: Int(uniforms.segments) * 2 + 2, instanceCount: Int(uniforms.hairs * uniforms.strands.rounded(.up)))
        encoder.setRenderPipelineState(pipelines.mote)
        encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: detail.motes)
        encoder.endEncoding()
    }

    /// Two blurs, each across and then down, of the picture at a quarter and at a sixteenth of its size.
    private func drawGlow(of canvas: Canvas, into buffer: MTLCommandBuffer) {
        let chain = [canvas.scene] + canvas.halves
        for index in 1..<chain.count {
            let (from, to) = (chain[index - 1], chain[index])
            let threshold: Float = index == 1 ? 0.12 : 0
            var step = index.isMultiple(of: 2) ? SIMD3<Float>(0, 1 / Float(to.height), threshold) : SIMD3<Float>(1 / Float(to.width), 0, threshold)
            fill(to, with: pipelines.blur, in: buffer) {
                $0.setFragmentTexture(from, index: 0)
                $0.setFragmentBytes(&step, length: MemoryLayout<SIMD3<Float>>.stride, index: 0)
            }
        }
    }

    private func fill(_ target: MTLTexture, with pipeline: MTLRenderPipelineState, in buffer: MTLCommandBuffer, _ bind: (MTLRenderCommandEncoder) -> Void) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else {
            return
        }
        encoder.setRenderPipelineState(pipeline)
        bind(encoder)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    /// The textures for a target of this size, made anew only when the size changed.
    private func canvas(for target: MTLTexture) -> Canvas? {
        let share = min(1, detail.tallest / Double(max(target.height, 1)))
        let width = max(Int(Double(target.width) * share), 1), height = max(Int(Double(target.height) * share), 1)
        if let canvas, canvas.scene.width == width, canvas.scene.height == height {
            return canvas
        }
        func texture(_ width: Int, _ height: Int, _ format: MTLPixelFormat, isPassing: Bool = false) -> MTLTexture? {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: max(width, 1), height: max(height, 1), mipmapped: false)
            descriptor.usage = isPassing ? .renderTarget : [.renderTarget, .shaderRead]
            descriptor.storageMode = isPassing && device.supportsFamily(.apple1) ? .memoryless : .private
            return device.makeTexture(descriptor: descriptor)
        }
        let halves = [4, 4, 16, 16].compactMap { texture(width / $0, height / $0, Self.format) }
        guard let scene = texture(width, height, Self.format), let depth = texture(width, height, .depth32Float, isPassing: true), halves.count == 4 else {
            return nil
        }
        canvas = Canvas(scene: scene, depth: depth, halves: halves)
        return canvas
    }

    /// One picture with premultiplied alpha, for a test, a share picture and a person to look at.
    func snapshot(_ frame: MidgarRingFrame, width: Int, height: Int) -> CGImage? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: pixelFormat, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        guard let target = device.makeTexture(descriptor: descriptor), let buffer = encode(frame, to: target) else {
            return nil
        }
        buffer.commit()
        buffer.waitUntilCompleted()
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        target.getBytes(&pixels, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        let layout = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let provider = CGDataProvider(data: Data(pixels) as CFData) else {
            return nil
        }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: layout), provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }
}
#endif
