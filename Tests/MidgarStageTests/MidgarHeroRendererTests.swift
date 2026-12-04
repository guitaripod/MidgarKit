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

    private func draw(_ look: MidgarHeroLook, onDark: Bool = true, moment: MidgarHeroMoment = MidgarHeroMoment(time: 4)) throws -> Pixels {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let renderer = try MidgarHeroRenderer(device: device)
        let placement = MidgarHeroPlacement.framed(width: 64, height: 36, bleedTop: 6, bleedLeft: 8, bleedBottom: 12, bleedRight: 8)
        let frame = MidgarHeroDirector.frame(look: look, moment: moment, aspect: placement.aspect)
        let image = try #require(renderer.snapshot(
            frame, look: look, pictures: [], placement: placement, onDark: onDark, pixelsPerPoint: 3, width: Self.width, height: Self.height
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
        return Pixels(bytes: bytes)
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

    @Test func aCelebrationIsBrighterThanTheStageAtRest() throws {
        let look = MidgarHeroLook(palette: [MidgarHeroColor(hex: 0xFF8A3D)], motes: .none)
        let rest = try draw(look, moment: MidgarHeroMoment(time: 4))
        let party = try draw(look, moment: MidgarHeroMoment(time: 4, celebratedAt: 3.7))
        let lit: (Pixels) -> Int = { pixels in stride(from: 3, to: pixels.bytes.count, by: 4).reduce(0) { $0 + Int(pixels.bytes[$1]) } }
        #expect(lit(party) > lit(rest))
    }
}
#endif
