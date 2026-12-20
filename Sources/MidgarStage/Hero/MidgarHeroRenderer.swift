#if canImport(Metal) && canImport(QuartzCore)
import CoreGraphics
import Foundation
import Metal
import MetalKit
import MidgarCore
import QuartzCore
import simd

/// Mirrors `HeroUniforms` in Shaders/Hero.metal byte for byte.
struct MidgarHeroUniforms {
    var viewport = SIMD4<Float>()
    var content = SIMD4<Float>(1, 0, 0, 1)
    var clock = SIMD4<Float>()
    var style = SIMD4<Float>()
    var focus = SIMD4<Float>()
    var events = SIMD4<Float>(-1, -1, 0, 0)
    var fades = SIMD4<Float>()
    var reach = SIMD4<Float>()
    var palette: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) = (SIMD4(), SIMD4(), SIMD4(), SIMD4())
    var spectrum: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) =
        (SIMD4(), SIMD4(), SIMD4(), SIMD4(), SIMD4(), SIMD4())
    var glints: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) =
        (SIMD4(), SIMD4(), SIMD4(), SIMD4(), SIMD4(), SIMD4(), SIMD4(), SIMD4())
}

/// Mirrors `HeroCard` in Shaders/Hero.metal byte for byte.
struct MidgarHeroCardUniforms {
    var transform = matrix_identity_float4x4
    var shape = SIMD4<Float>()
    var light = SIMD4<Float>()
    var shadow = SIMD4<Float>()
}

/// A card's picture, uploaded for the stage. Making one uploads a whole picture with its smaller copies, so it is
/// made off the main thread and handed over; nothing touches the texture afterwards.
public struct MidgarHeroPicture: @unchecked Sendable {
    let texture: MTLTexture
    /// Width over height.
    public let shape: Double
    /// The corner radius as a share of the card's height.
    let corner: Double
    /// Whether the picture has a shape of its own, cut out of a clear ground, instead of filling a card.
    let isCutout: Bool
}

/// Where the hero's own frame lies inside the surface it is drawn on. The light may reach past the frame, to the
/// edges of the sheet around it, while the cards keep to the frame.
public struct MidgarHeroPlacement: Sendable, Equatable {
    /// The frame's height over the surface's.
    public var scale: Double
    /// The frame's centre from the surface's, in surface units: the surface is 2 tall, x to the right and y up.
    public var offsetX: Double
    public var offsetY: Double
    /// The frame's width over its height.
    public var aspect: Double
    /// How much of the surface's height the light takes to fade in from the top and out at the bottom, and how
    /// much of its width at each side.
    public var fadeTop: Double
    public var fadeBottom: Double
    public var fadeSides: Double
    /// How far above the frame's top the page the hero is on ends, in the frame's own units, where the frame is 2
    /// tall. The light rises through all of it, behind a navigation bar or a close button, and meets the page's
    /// top edge at strength instead of fading out at the frame's. Nil where the light keeps to its frame.
    public var rise: Double?

    public init(
        scale: Double = 1, offsetX: Double = 0, offsetY: Double = 0, aspect: Double,
        fadeTop: Double = 0.1, fadeBottom: Double = 0.22, fadeSides: Double = 0.08, rise: Double? = nil
    ) {
        self.scale = scale
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.aspect = aspect
        self.fadeTop = fadeTop
        self.fadeBottom = fadeBottom
        self.fadeSides = fadeSides
        self.rise = rise
    }

    /// Where a hero `width` by `height` points lies inside the surface its light reaches, which is wider than the
    /// hero by the bleed on each edge. The light fades over the bleed at the top and the sides, and over the bleed
    /// and the foot of the frame at the bottom, where a paywall's headline begins.
    ///
    /// - Parameter rise: how many points above the hero the page it is on ends, when the light is to rise that far.
    ///   The surface then grows by as much, and the top bleed lies above the page's edge, where the light fades
    ///   out of sight until the page is pulled down.
    public static func framed(
        width: Double, height: Double, bleedTop: Double, bleedLeft: Double, bleedBottom: Double, bleedRight: Double,
        rise: Double? = nil
    ) -> MidgarHeroPlacement {
        let above = bleedTop + max(rise ?? 0, 0)
        let surfaceWidth = width + bleedLeft + bleedRight
        let surfaceHeight = height + above + bleedBottom
        return MidgarHeroPlacement(
            scale: height / surfaceHeight,
            offsetX: (bleedLeft - bleedRight) / surfaceHeight,
            offsetY: (bleedBottom - above) / surfaceHeight,
            aspect: width / height,
            fadeTop: max(bleedTop / surfaceHeight, 0.001),
            fadeBottom: (bleedBottom + height * footShare) / surfaceHeight,
            fadeSides: max(max(bleedLeft, bleedRight) / surfaceWidth, 0.001),
            rise: rise.map { max($0, 0) * 2 / height }
        )
    }

    /// The share of the frame's own height, at its foot, over which the light has already begun to fade.
    static let footShare = 0.16
}

/// Draws a hero with Metal: the light at a third of the surface's pixels, since it is soft everywhere, then that
/// light, the motes and the cards at every pixel, into a clear surface with premultiplied alpha so whatever lies
/// behind the hero shows through.
///
/// The shaders are compiled with the app (`Shaders/Hero.metal`). It holds no actor and is not safe on two threads
/// at once: the scene takes one lock around every call, and the tests use it from one thread.
public final class MidgarHeroRenderer: @unchecked Sendable {
    public enum Failure: Error {
        case noCommandQueue
        case shaders(String)
        case pipeline(String)
        case noSampler
        case noBlankPicture
    }

    public let device: MTLDevice
    public let pixelFormat: MTLPixelFormat
    private let queue: MTLCommandQueue
    private let parts: Parts
    private var light: MTLTexture?
    private var lightDrawnAt: Double?

    /// The share of the surface's pixels, along each edge, the light is drawn at.
    static let lightScale = 1.0 / 3.0
    /// The share a spectrum's light is drawn at: its bars are sharp, so finer than the soft lights, yet a quarter of
    /// the pixels of the whole surface.
    static let spectrumLightScale = 0.5
    /// The share a rain's light is drawn at: its glyphs are strokes a point or so wide, which the soft lights' share
    /// would blur into smudges.
    static let rainLightScale = 2.0 / 3.0
    static let lightFormat = MTLPixelFormat.rgba16Float
    /// The light is redrawn at most this often: it flows slowly, and the cards move over it at the display's rate.
    static let lightInterval = 1.0 / 31.0
    static let sparks = 56
    /// The light takes a card's colours from the copy of its picture about this many pixels across: small enough
    /// that no shape in the picture shows in the light, large enough that its colours keep their places.
    static let lightSourceEdge: Float = 12
    /// How far the camera stands from the cards' plane, in stage units.
    static let cameraDistance: Float = 4.2

    /// Builds a renderer, compiling its pipelines unless another hero in this process already has: a second paywall
    /// opens on the ones the first one made.
    public init(device: MTLDevice, pixelFormat: MTLPixelFormat = .bgra8Unorm) throws {
        guard let queue = device.makeCommandQueue() else { throw Failure.noCommandQueue }
        self.device = device
        self.pixelFormat = pixelFormat
        self.queue = queue
        parts = try Parts.shared(device: device, pixelFormat: pixelFormat)
    }

    /// Compiles the pipelines ahead of the first hero, off the main thread, so the first paywall opens on a stage
    /// that is ready. An app calls it at launch; the work waits for `delay`, until the launch has had the
    /// processor to itself.
    public static func prepare(pixelFormat: MTLPixelFormat = .bgra8Unorm, after delay: Duration = .seconds(2)) {
        Task.detached(priority: .utility) {
            try? await Task.sleep(for: delay)
            guard let device = MTLCreateSystemDefaultDevice() else { return }
            let began = CACurrentMediaTime()
            do {
                _ = try Parts.shared(device: device, pixelFormat: pixelFormat)
                MidgarLog.info("Hero pipelines ready in \(Int((CACurrentMediaTime() - began) * 1000)) ms", category: .ui)
            } catch {
                MidgarLog.error("Hero pipelines could not be built: \(error)", category: .ui)
            }
        }
    }

    /// The pipelines and samplers every hero in the process shares. Metal's state objects never change once made
    /// and may be used from any thread, so one set serves every renderer; the lock only guards the table they are
    /// kept in.
    final class Parts: @unchecked Sendable {
        let light: MTLRenderPipelineState
        let composite: MTLRenderPipelineState
        let mote: MTLRenderPipelineState
        let spark: MTLRenderPipelineState
        let card: MTLRenderPipelineState
        let shadow: MTLRenderPipelineState
        let pictureSampler: MTLSamplerState
        let lightSampler: MTLSamplerState
        let blank: MTLTexture

        private static let lock = NSLock()
        /// Guarded by `lock`.
        nonisolated(unsafe) private static var made: [String: Parts] = [:]

        static func shared(device: MTLDevice, pixelFormat: MTLPixelFormat) throws -> Parts {
            let key = "\(device.registryID)-\(pixelFormat.rawValue)"
            return try lock.withLock {
                if let parts = made[key] { return parts }
                let parts = try Parts(device: device, pixelFormat: pixelFormat)
                made[key] = parts
                return parts
            }
        }

        private init(device: MTLDevice, pixelFormat: MTLPixelFormat) throws {
            let library: MTLLibrary
            do {
                library = try device.makeDefaultLibrary(bundle: .module)
            } catch {
                throw Failure.shaders(String(describing: error))
            }
            light = try MidgarHeroRenderer.pipeline(device, library, "hero_screen_vertex", "hero_light_fragment", format: MidgarHeroRenderer.lightFormat, blends: false)
            composite = try MidgarHeroRenderer.pipeline(device, library, "hero_screen_vertex", "hero_composite_fragment", format: pixelFormat, blends: true)
            mote = try MidgarHeroRenderer.pipeline(device, library, "hero_mote_vertex", "hero_mote_fragment", format: pixelFormat, blends: true)
            spark = try MidgarHeroRenderer.pipeline(device, library, "hero_spark_vertex", "hero_mote_fragment", format: pixelFormat, blends: true)
            card = try MidgarHeroRenderer.pipeline(device, library, "hero_card_vertex", "hero_card_fragment", format: pixelFormat, blends: true)
            shadow = try MidgarHeroRenderer.pipeline(device, library, "hero_shadow_vertex", "hero_shadow_fragment", format: pixelFormat, blends: true)
            pictureSampler = try MidgarHeroRenderer.sampler(device, anisotropy: 4)
            lightSampler = try MidgarHeroRenderer.sampler(device, anisotropy: 1)
            blank = try MidgarHeroRenderer.blankPicture(device)
        }
    }

    // MARK: Pictures

    /// The longest edge a card's picture is uploaded at. A larger one is scaled down to it.
    public static let longestEdge = 1024

    /// Uploads a card's picture with its smaller copies, which the stage samples for blur and for the light.
    public static func picture(from image: CGImage, corner: Double, isCutout: Bool, device: MTLDevice) -> MidgarHeroPicture? {
        guard let fitted = fit(image, isCutout: isCutout) else { return nil }
        do {
            let texture = try MTKTextureLoader(device: device).newTexture(cgImage: fitted, options: [
                .generateMipmaps: true,
                .SRGB: false,
                .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue),
                .textureStorageMode: NSNumber(value: MTLStorageMode.private.rawValue),
            ])
            let shape = Double(fitted.width) / Double(max(fitted.height, 1))
            return MidgarHeroPicture(texture: texture, shape: shape, corner: min(max(corner, 0), 0.5), isCutout: isCutout)
        } catch {
            MidgarLog.error("Hero picture upload failed: \(error.localizedDescription)", category: .ui)
            return nil
        }
    }

    /// Redraws a picture in sRGB with premultiplied alpha at no more than ``longestEdge``, so every card reaches the
    /// shader in the same form whatever file it came from.
    private static func fit(_ image: CGImage, isCutout: Bool) -> CGImage? {
        let longest = max(image.width, image.height)
        guard longest > 0 else { return nil }
        let scale = min(1, Double(longestEdge) / Double(longest))
        let width = max(Int((Double(image.width) * scale).rounded()), 1)
        let height = max(Int((Double(image.height) * scale).rounded()), 1)
        let alpha = isCutout ? CGImageAlphaInfo.premultipliedLast : CGImageAlphaInfo.noneSkipLast
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: alpha.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    // MARK: Drawing

    /// Draws one frame into `target` and, when given, presents `drawable` with it.
    public func draw(
        _ frame: MidgarHeroFrame, look: MidgarHeroLook, pictures: [MidgarHeroPicture], placement: MidgarHeroPlacement,
        onDark: Bool, energy: Double, tilt: SIMD2<Float>, pixelsPerPoint: Double,
        to target: MTLTexture, presenting drawable: CAMetalDrawable? = nil
    ) {
        guard let buffer = encode(
            frame, look: look, pictures: pictures, placement: placement, onDark: onDark, energy: energy, tilt: tilt,
            pixelsPerPoint: pixelsPerPoint, to: target
        ) else { return }
        if let drawable { buffer.present(drawable) }
        buffer.commit()
    }

    /// Encodes one frame into a command buffer of its own, which the caller presents or waits for.
    func encode(
        _ frame: MidgarHeroFrame, look: MidgarHeroLook, pictures: [MidgarHeroPicture], placement: MidgarHeroPlacement,
        onDark: Bool, energy: Double, tilt: SIMD2<Float>, pixelsPerPoint: Double, to target: MTLTexture
    ) -> MTLCommandBuffer? {
        guard let buffer = queue.makeCommandBuffer() else { return nil }
        let front = frontPicture(of: frame, pictures: pictures)
        var uniforms = uniforms(
            frame, look: look, placement: placement, onDark: onDark, energy: energy, tilt: tilt,
            pixelsPerPoint: pixelsPerPoint, width: target.width, height: target.height, front: front
        )
        drawLight(&uniforms, look: look, front: front, frame: frame, width: target.width, height: target.height, into: buffer)
        drawSurface(&uniforms, frame: frame, look: look, pictures: pictures, placement: placement, into: buffer, target: target)
        return buffer
    }

    /// The picture the light takes its colours from: the nearest card's.
    private func frontPicture(of frame: MidgarHeroFrame, pictures: [MidgarHeroPicture]) -> MidgarHeroPicture? {
        guard let nearest = frame.poses.last(where: { $0.opacity > 0.5 }), pictures.indices.contains(nearest.card) else { return nil }
        return pictures[nearest.card]
    }

    private func uniforms(
        _ frame: MidgarHeroFrame, look: MidgarHeroLook, placement: MidgarHeroPlacement, onDark: Bool, energy: Double,
        tilt: SIMD2<Float>, pixelsPerPoint: Double, width: Int, height: Int, front: MidgarHeroPicture?
    ) -> MidgarHeroUniforms {
        var uniforms = MidgarHeroUniforms()
        uniforms.viewport = SIMD4(Float(width), Float(height), Float(width) / Float(max(height, 1)), Float(pixelsPerPoint))
        uniforms.content = SIMD4(Float(placement.scale), Float(placement.offsetX), Float(placement.offsetY), Float(placement.aspect))
        uniforms.clock = SIMD4(
            Float(frame.lightTime.truncatingRemainder(dividingBy: 3600)), Float(frame.fade), Float(min(max(energy, 0), 1)),
            front?.isCutout == true ? 1 : 0
        )
        let followsCard = look.lightFollowsCards && front != nil
        uniforms.style = SIMD4(Float(look.atmosphere.rawValue), onDark ? 1 : 0, Float(look.motes.rawValue), followsCard ? 1 : 0)
        uniforms.focus = SIMD4(Float(frame.focusX), Float(frame.focusY), Float(frame.focusHalfWidth), Float(frame.focusHalfHeight))
        uniforms.events = SIMD4(Float(frame.pulseAge ?? -1), Float(frame.celebrateAge ?? -1), tilt.x, tilt.y)
        let levels = Float((front?.texture.mipmapLevelCount ?? 1) - 1)
        uniforms.fades = SIMD4(Float(placement.fadeTop), Float(placement.fadeBottom), Float(placement.fadeSides), min(max(levels - log2(Self.lightSourceEdge), 0), levels))
        let glints = Array(look.glints.prefix(MidgarHeroLook.mostGlints))
        let glintShare = glints.isEmpty ? 0 : Float(min(max(look.glintShare, 0), 1))
        uniforms.reach = SIMD4(Float(1 + (placement.rise ?? 0)), placement.rise == nil ? 0 : 1, glintShare, Float(glints.count))
        let colours = look.colours(onDark: onDark).map { SIMD4(Float($0.red), Float($0.green), Float($0.blue), 1) }
        uniforms.palette = (colours[0], colours[1], colours[2], colours[3])
        uniforms.spectrum = Self.packed(frame.spectrum)
        uniforms.glints = Self.packed(glints)
        return uniforms
    }

    /// The glints as the shader reads them, black past the last one handed over.
    static func packed(_ glints: [MidgarHeroColor]) -> (
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>
    ) {
        let glint = { (index: Int) -> SIMD4<Float> in
            guard index < glints.count else { return SIMD4() }
            return SIMD4(Float(glints[index].red), Float(glints[index].green), Float(glints[index].blue), 1)
        }
        return (glint(0), glint(1), glint(2), glint(3), glint(4), glint(5), glint(6), glint(7))
    }

    /// The music's bands as the shader reads them, four to a vector, silent past the last one handed over.
    static func packed(_ bands: [Float]) -> (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) {
        let band = { (index: Int) -> Float in index < bands.count ? min(max(bands[index], 0), 1) : 0 }
        let vector = { (first: Int) in SIMD4(band(first), band(first + 1), band(first + 2), band(first + 3)) }
        return (vector(0), vector(4), vector(8), vector(12), vector(16), vector(20))
    }

    /// Draws the light into its own texture, unless the one from a moment ago still holds. A spectrum's bars are
    /// sharp and follow the music, so its light is drawn finer and every frame.
    private func drawLight(
        _ uniforms: inout MidgarHeroUniforms, look: MidgarHeroLook, front: MidgarHeroPicture?, frame: MidgarHeroFrame, width: Int, height: Int,
        into buffer: MTLCommandBuffer
    ) {
        let isSpectrum = look.atmosphere == .spectrum
        let scale = isSpectrum ? Self.spectrumLightScale : look.atmosphere == .rain ? Self.rainLightScale : Self.lightScale
        let lightWidth = max(Int((Double(width) * scale).rounded()), 16)
        let lightHeight = max(Int((Double(height) * scale).rounded()), 16)
        let isFresh = light?.width == lightWidth && light?.height == lightHeight
        let eventful = frame.pulseAge != nil || frame.celebrateAge != nil || isSpectrum
        if isFresh, !eventful, let drawn = lightDrawnAt, abs(frame.lightTime - drawn) < Self.lightInterval {
            return
        }
        if !isFresh {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.lightFormat, width: lightWidth, height: lightHeight, mipmapped: false)
            descriptor.usage = [.renderTarget, .shaderRead]
            descriptor.storageMode = .private
            light = device.makeTexture(descriptor: descriptor)
        }
        guard let light else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = light
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.setRenderPipelineState(parts.light)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<MidgarHeroUniforms>.stride, index: 0)
        encoder.setFragmentTexture(front?.texture ?? parts.blank, index: 0)
        encoder.setFragmentSamplerState(parts.lightSampler, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        lightDrawnAt = frame.lightTime
    }

    /// Draws the light, the motes, the cards and the sparks of a celebration over a clear surface.
    private func drawSurface(
        _ uniforms: inout MidgarHeroUniforms, frame: MidgarHeroFrame, look: MidgarHeroLook, pictures: [MidgarHeroPicture],
        placement: MidgarHeroPlacement, into buffer: MTLCommandBuffer, target: MTLTexture
    ) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let length = MemoryLayout<MidgarHeroUniforms>.stride
        encoder.setVertexBytes(&uniforms, length: length, index: 0)
        encoder.setFragmentBytes(&uniforms, length: length, index: 0)
        if let light {
            encoder.setRenderPipelineState(parts.composite)
            encoder.setFragmentTexture(light, index: 0)
            encoder.setFragmentSamplerState(parts.lightSampler, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        if look.motes != .none, look.moteCount > 0 {
            encoder.setRenderPipelineState(parts.mote)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: look.moteCount)
        }
        drawCards(frame, pictures: pictures, placement: placement, surfaceAspect: Double(uniforms.viewport.z), onDark: uniforms.style.y > 0.5, with: encoder)
        if frame.celebrateAge != nil {
            encoder.setRenderPipelineState(parts.spark)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: Self.sparks)
        }
        encoder.endEncoding()
    }

    private func drawCards(
        _ frame: MidgarHeroFrame, pictures: [MidgarHeroPicture], placement: MidgarHeroPlacement, surfaceAspect: Double,
        onDark: Bool, with encoder: MTLRenderCommandEncoder
    ) {
        guard !frame.poses.isEmpty else { return }
        let view = Self.surfaceTransform(placement, surfaceAspect: surfaceAspect)
            * Self.perspective(aspect: Float(placement.aspect))
            * Self.translation(0, 0, -Self.cameraDistance)
            * Self.rotation(yaw: frame.groupYaw, pitch: frame.groupPitch, roll: frame.groupRoll)
        encoder.setFragmentSamplerState(parts.pictureSampler, index: 0)
        let length = MemoryLayout<MidgarHeroCardUniforms>.stride
        for pose in frame.poses where pose.opacity > 0.003 && pictures.indices.contains(pose.card) {
            let picture = pictures[pose.card]
            var card = MidgarHeroCardUniforms()
            card.transform = view
                * Self.translation(Float(pose.x), Float(pose.y), Float(pose.z))
                * Self.rotation(yaw: pose.yaw, pitch: pose.pitch, roll: pose.roll)
                * Self.scale(Float(pose.height * picture.shape), Float(pose.height), 1)
            let levels = Float(picture.texture.mipmapLevelCount - 1)
            card.shape = SIMD4(Float(picture.shape), Float(picture.corner), Float(pose.blur) * min(levels, 3.4), Float(pose.opacity))
            card.light = SIMD4(Float(pose.dim), Float(pose.gloss), 1, picture.isCutout ? 1 : 0)
            card.shadow = SIMD4(0, -0.05, 0.085, onDark ? 0.5 : 0.26)
            encoder.setVertexBytes(&card, length: length, index: 1)
            encoder.setFragmentBytes(&card, length: length, index: 1)
            encoder.setFragmentTexture(picture.texture, index: 0)
            encoder.setRenderPipelineState(parts.shadow)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            encoder.setRenderPipelineState(parts.card)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
    }

    // MARK: Setup

    fileprivate static func pipeline(
        _ device: MTLDevice, _ library: MTLLibrary, _ vertex: String, _ fragment: String, format: MTLPixelFormat, blends: Bool
    ) throws -> MTLRenderPipelineState {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: vertex)
        descriptor.fragmentFunction = library.makeFunction(name: fragment)
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = format
        if blends {
            attachment.isBlendingEnabled = true
            attachment.sourceRGBBlendFactor = .one
            attachment.sourceAlphaBlendFactor = .one
            attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
            attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        do {
            return try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            throw Failure.pipeline("\(vertex)/\(fragment): \(error)")
        }
    }

    fileprivate static func sampler(_ device: MTLDevice, anisotropy: Int) throws -> MTLSamplerState {
        let descriptor = MTLSamplerDescriptor()
        descriptor.minFilter = .linear
        descriptor.magFilter = .linear
        descriptor.mipFilter = .linear
        descriptor.sAddressMode = .clampToEdge
        descriptor.tAddressMode = .clampToEdge
        descriptor.maxAnisotropy = anisotropy
        guard let sampler = device.makeSamplerState(descriptor: descriptor) else { throw Failure.noSampler }
        return sampler
    }

    /// One clear pixel, bound where no picture hangs.
    fileprivate static func blankPicture(_ device: MTLDevice) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
        descriptor.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: descriptor) else { throw Failure.noBlankPicture }
        var pixel: [UInt8] = [0, 0, 0, 0]
        texture.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &pixel, bytesPerRow: 4)
        return texture
    }

    // MARK: Geometry

    /// Moves what was drawn for the hero's own frame to where that frame lies on the surface.
    static func surfaceTransform(_ placement: MidgarHeroPlacement, surfaceAspect: Double) -> simd_float4x4 {
        let scale = Float(placement.scale)
        var matrix = matrix_identity_float4x4
        matrix.columns.0.x = scale * Float(placement.aspect / max(surfaceAspect, 0.001))
        matrix.columns.1.y = scale
        matrix.columns.3.x = Float(placement.offsetX / max(surfaceAspect, 0.001))
        matrix.columns.3.y = Float(placement.offsetY)
        return matrix
    }

    /// A camera whose view at the cards' plane is exactly the frame: 2 units tall and `aspect` times that wide.
    static func perspective(aspect: Float) -> simd_float4x4 {
        let near: Float = 0.1
        let far: Float = 40
        let focal = cameraDistance
        return simd_float4x4(columns: (
            SIMD4(focal / max(aspect, 0.001), 0, 0, 0),
            SIMD4(0, focal, 0, 0),
            SIMD4(0, 0, far / (near - far), -1),
            SIMD4(0, 0, near * far / (near - far), 0)
        ))
    }

    static func translation(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        var matrix = matrix_identity_float4x4
        matrix.columns.3 = SIMD4(x, y, z, 1)
        return matrix
    }

    static func scale(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        simd_float4x4(diagonal: SIMD4(x, y, z, 1))
    }

    static func rotation(yaw: Double, pitch: Double, roll: Double) -> simd_float4x4 {
        let turn = simd_quatf(angle: Float(yaw), axis: SIMD3(0, 1, 0))
            * simd_quatf(angle: Float(pitch), axis: SIMD3(1, 0, 0))
            * simd_quatf(angle: Float(roll), axis: SIMD3(0, 0, 1))
        return simd_float4x4(turn)
    }
}
#endif
