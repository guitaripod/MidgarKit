#if os(macOS)
import CoreGraphics
import Metal
import Testing
@testable import MidgarStage

/// Draws real frames with Metal and reads their pixels back.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
struct MidgarHeroRendererTests {
    private static let width = 240
    private static let height = 160

    private struct Pixels {
        let bytes: [UInt8]

        func alpha(x: Int, y: Int) -> UInt8 { bytes[(y * MidgarHeroRendererTests.width + x) * 4 + 3] }

        var mostAlpha: UInt8 { stride(from: 3, to: bytes.count, by: 4).map { bytes[$0] }.max() ?? 0 }

        /// Whether no colour is brighter than its own alpha, which is what premultiplied means.
        var isPremultiplied: Bool {
            stride(from: 0, to: bytes.count, by: 4).allSatisfy { max(bytes[$0], bytes[$0 + 1], bytes[$0 + 2]) <= bytes[$0 + 3] }
        }
    }

    private struct Drawn {
        let pixels: Pixels
        let frame: MidgarHeroFrame
        let placement: MidgarHeroPlacement

        /// The light's strength at a point of the hero's own frame, which is 2 tall with y up.
        func alpha(atX x: Double, y: Double) -> Int {
            let stageX = x * placement.scale + placement.offsetX
            let stageY = y * placement.scale + placement.offsetY
            let surfaceAspect = Double(MidgarHeroRendererTests.width) / Double(MidgarHeroRendererTests.height)
            let column = Int(((stageX / surfaceAspect + 1) / 2 * Double(MidgarHeroRendererTests.width)).rounded())
            let row = Int(((1 - stageY) / 2 * Double(MidgarHeroRendererTests.height)).rounded())
            return Int(pixels.alpha(
                x: min(max(column, 0), MidgarHeroRendererTests.width - 1), y: min(max(row, 0), MidgarHeroRendererTests.height - 1)
            ))
        }
    }

    private func draw(_ look: MidgarHeroLook, onDark: Bool = true, moment: MidgarHeroMoment = MidgarHeroMoment(time: 4)) throws -> Pixels {
        try render(look, onDark: onDark, moment: moment, pictures: { _ in [] }).pixels
    }

    private static let framed = MidgarHeroPlacement.framed(width: 64, height: 36, bleedTop: 6, bleedLeft: 8, bleedBottom: 12, bleedRight: 8)

    private func render(
        _ look: MidgarHeroLook, onDark: Bool = true, moment: MidgarHeroMoment, placement: MidgarHeroPlacement = framed,
        pictures: (MTLDevice) throws -> [MidgarHeroPicture]
    ) throws -> Drawn {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let renderer = try MidgarHeroRenderer(device: device)
        let frame = MidgarHeroDirector.frame(look: look, moment: moment, aspect: placement.aspect)
        let image = try #require(renderer.snapshot(
            frame, look: look, pictures: try pictures(device), placement: placement, onDark: onDark, pixelsPerPoint: 3,
            width: Self.width, height: Self.height
        ))
        var bytes = [UInt8](repeating: 0, count: Self.width * Self.height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try #require(CGContext(
                data: buffer.baseAddress, width: Self.width, height: Self.height, bitsPerComponent: 8, bytesPerRow: Self.width * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: Self.width, height: Self.height))
        }
        return Drawn(pixels: Pixels(bytes: bytes), frame: frame, placement: placement)
    }

    /// A cut-out with nothing in it, so a frame shows only the light behind the place it hangs.
    private func clearCutout(device: MTLDevice) throws -> MidgarHeroPicture {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 128, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let image = try #require(context.makeImage())
        return try #require(MidgarHeroRenderer.picture(from: image, corner: 0, isCutout: true, device: device))
    }

    @Test(arguments: MidgarHeroLook.Atmosphere.allCases)
    func everyAtmosphereLightsTheMiddleAndLeavesTheEdgesClear(_ atmosphere: MidgarHeroLook.Atmosphere) throws {
        let palette = [0xFF8A3D, 0x5856D6, 0xBF5AF2, 0x64D2FF].map { MidgarHeroColor(hex: $0) }
        for onDark in [true, false] {
            let pixels = try draw(MidgarHeroLook(atmosphere: atmosphere, palette: palette, motes: .none), onDark: onDark)
            #expect(pixels.mostAlpha > 40, "\(atmosphere) draws no light, on dark \(onDark)")
            #expect(pixels.isPremultiplied)
            for x in stride(from: 0, to: Self.width, by: 7) {
                #expect(pixels.alpha(x: x, y: 0) <= 2, "\(atmosphere) reaches the top edge at \(x)")
                #expect(pixels.alpha(x: x, y: Self.height - 1) <= 2, "\(atmosphere) reaches the bottom edge at \(x)")
            }
            for y in stride(from: 0, to: Self.height, by: 7) {
                #expect(pixels.alpha(x: 0, y: y) <= 2, "\(atmosphere) reaches the left edge at \(y)")
                #expect(pixels.alpha(x: Self.width - 1, y: y) <= 2, "\(atmosphere) reaches the right edge at \(y)")
            }
        }
    }

    /// Under a navigation bar the light is alive just below the page's top edge, where a hero that keeps to its
    /// frame has long faded, and it still fades out above that edge, over the bleed.
    @Test(arguments: MidgarHeroLook.Atmosphere.allCases)
    func everyAtmosphereRisesToTheTopOfItsPage(_ atmosphere: MidgarHeroLook.Atmosphere) throws {
        let palette = [0xFF8A3D, 0x5856D6, 0xBF5AF2, 0x64D2FF].map { MidgarHeroColor(hex: $0) }
        let look = MidgarHeroLook(atmosphere: atmosphere, palette: palette, motes: .none)
        let risen = MidgarHeroPlacement.framed(width: 64, height: 24, bleedTop: 6, bleedLeft: 8, bleedBottom: 12, bleedRight: 8, rise: 12)
        var kept = risen
        kept.rise = nil
        let underTheEdge = 1 + (risen.rise ?? 0) * 0.85
        let strongest: (Drawn) -> Int = { drawn in
            stride(from: -1.6, through: 1.6, by: 0.2).map { drawn.alpha(atX: $0, y: underTheEdge) }.max() ?? 0
        }
        let rising = try render(look, moment: MidgarHeroMoment(time: 4), placement: risen, pictures: { _ in [] })
        let keeping = try render(look, moment: MidgarHeroMoment(time: 4), placement: kept, pictures: { _ in [] })
        #expect(strongest(rising) >= 24, "\(atmosphere) leaves the top of its page dark")
        #expect(strongest(rising) > strongest(keeping) * 2, "\(atmosphere) rises no further than a hero that keeps to its frame")
        for x in stride(from: 0, to: Self.width, by: 7) {
            #expect(rising.pixels.alpha(x: x, y: 0) <= 2, "\(atmosphere) does not fade above its page at \(x)")
        }
    }

    /// A spectrum draws the music it hears: loud lows stand tall in the middle, where silence leaves a low ripple, and
    /// the highs stay low at the sides.
    @Test func aSpectrumStandsTallWhereTheMusicIsLoud() throws {
        let look = MidgarHeroLook(atmosphere: .spectrum, palette: [MidgarHeroColor(hex: 0xFF8A3D), MidgarHeroColor(hex: 0x5856D6)], motes: .none)
        let lows = (0..<MidgarHeroSound.mostBands).map { Float($0 < 6 ? 0.95 : 0.05) }
        let quiet = try render(look, moment: MidgarHeroMoment(time: 4), pictures: { _ in [] })
        let loud = try render(look, moment: MidgarHeroMoment(time: 4, energy: 0.8, spectrum: lows), pictures: { _ in [] })
        let high = 0.6
        #expect(loud.alpha(atX: 0, y: high) > 120, "loud lows stand no taller than the middle of the frame")
        #expect(quiet.alpha(atX: 0, y: high) < 40, "silence stands as tall as music")
        #expect(loud.alpha(atX: 1.4, y: high) < 40, "quiet highs at the side stand tall")
    }

    /// A rain falls in the palette until it is handed glints, and then a share of its streams falls in them: green rain
    /// shows no red at all, and a third of its streams in red shows plenty.
    @Test func aRainFallsInItsGlints() throws {
        let green = MidgarHeroLook(atmosphere: .rain, palette: [MidgarHeroColor(hex: 0x30D158)], motes: .none)
        var glinting = green
        glinting.glints = [MidgarHeroColor(hex: 0xFF2020)]
        glinting.glintShare = 0.34
        let reddish: (Pixels) -> Int = { pixels in
            stride(from: 0, to: pixels.bytes.count, by: 4).filter { index in
                let red = Int(pixels.bytes[index]), green = Int(pixels.bytes[index + 1])
                return red > 40 && red > green * 2
            }.count
        }
        let plain = try draw(green)
        let glinted = try draw(glinting)
        #expect(reddish(plain) == 0, "a green rain shows red")
        #expect(reddish(glinted) > 20, "a rain handed red glints shows none")
        #expect(glinted.isPremultiplied)
    }

    @Test func aCelebrationIsBrighterThanTheStageAtRest() throws {
        let look = MidgarHeroLook(palette: [MidgarHeroColor(hex: 0xFF8A3D)], motes: .none)
        let rest = try draw(look, moment: MidgarHeroMoment(time: 4))
        let party = try draw(look, moment: MidgarHeroMoment(time: 4, celebratedAt: 3.7))
        let lit: (Pixels) -> Int = { pixels in stride(from: 3, to: pixels.bytes.count, by: 4).reduce(0) { $0 + Int(pixels.bytes[$1]) } }
        #expect(lit(party) > lit(rest))
    }
    /// A glow is no brighter at the corner of a cut-out's frame than beside the frame at the distance a round light
    /// reaches that corner at. A light shaped like the frame is a fifth brighter at the corner.
    @Test func theLightBehindACutoutIsRound() throws {
        let look = MidgarHeroLook(atmosphere: .glow, palette: [MidgarHeroColor(hex: 0x8F59F7)], motes: .none, cardHeight: 0.4)
        let moment = MidgarHeroMoment(time: 4, cardShapes: [1], cardsShownAt: 0, isStill: true)
        let drawn = try render(look, moment: moment) { [try clearCutout(device: $0)] }
        let frame = drawn.frame
        let across = frame.focusHalfWidth, up = frame.focusHalfHeight
        let corners = [across, -across].map { drawn.alpha(atX: frame.focusX + $0, y: frame.focusY + up) }
        let beside = [across, -across].map { drawn.alpha(atX: frame.focusX + $0 * 2.0.squareRoot(), y: frame.focusY) }
        let corner = Double(corners.reduce(0, +)) / 2, side = Double(beside.reduce(0, +)) / 2
        #expect(side > 8, "The glow lights nothing beside the cut-out")
        #expect(corner <= side, "The glow is brighter at the corner of the cut-out's frame (\(corner)) than beside it (\(side))")
    }
}
#endif
