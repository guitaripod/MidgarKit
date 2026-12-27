import CoreGraphics
import Foundation
import Metal
import MidgarMedia
import Testing

@testable import MidgarMediaUI

/// Whether there is a GPU to ask: a machine that builds without a screen may have none.
private let hasPortal = MediaPortalKit.shared != nil

@Suite(.enabled(if: hasPortal)) struct MediaPortalRendererTests {
    private let width = 210, height = 456
    private let accent = MediaInk(hex: "#3478f6")!, ember = MediaInk(hex: "#ff453a")!

    private func ground(_ isDark: Bool) -> MediaInk { MediaInk(hex: isDark ? "#000000" : "#f2f2f7")! }

    private func reading(_ phase: MediaPortalReading.Phase, frame: MediaRect? = nil, corner: Double = 12) -> MediaPortalReading {
        MediaPortalReading(
            phase: phase, seed: 4, frame: frame ?? MediaRect(x: 20, y: 60, width: 170, height: 240), corner: corner,
            room: MediaRect(x: 0, y: 50, width: 210, height: 240), well: MediaPoint(x: 105, y: 400),
            width: Double(width), height: Double(height))
    }

    /// Draws `seconds` of a portal that is told `reading`, starting at `time`, and gives the last frame's colours.
    private func play(
        _ reading: MediaPortalReading, for seconds: Double, from time: Double, isDark: Bool, director: inout MediaPortalDirector,
        in room: MediaPortalDarkroom
    ) -> [MediaInk] {
        let frames = Int(seconds * 60)
        for index in 0...frames {
            let now = time + Double(index) / 60
            director.read(reading, at: now)
            room.renderer.paint(
                MediaPortalInks(accent: accent, ground: ground(isDark), isDark: isDark, ember: ember, temper: director.temper))
            room.expose(director.frame(at: now), read: index == frames)
        }
        let bytes = room.pixels()
        return stride(from: 0, to: bytes.count, by: 4).map {
            MediaInk(red: Double(bytes[$0 + 2]) / 255, green: Double(bytes[$0 + 1]) / 255, blue: Double(bytes[$0]) / 255)
        }
    }

    private func gap(_ one: MediaInk, _ other: MediaInk) -> Double {
        max(abs(one.red - other.red), abs(one.green - other.green), abs(one.blue - other.blue))
    }

    private func halves(_ left: CGColor, _ right: CGColor) throws -> CGImage {
        let context = try #require(
            CGContext(
                data: nil, width: 120, height: 180, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(left)
        context.fill(CGRect(x: 0, y: 0, width: 60, height: 180))
        context.setFillColor(right)
        context.fill(CGRect(x: 60, y: 0, width: 60, height: 180))
        return try #require(context.makeImage())
    }

    @Test func theShadersReadWhatIsWritten() {
        #expect(MemoryLayout<MediaPortalUniforms>.stride == 23 * MemoryLayout<SIMD4<Float>>.stride)
    }

    @Test(arguments: [true, false]) func itIsSeenOnEitherGroundAndLeavesTheRestOfTheRoomAlone(isDark: Bool) throws {
        let room = try #require(MediaPortalDarkroom(width: width, height: height))
        var director = MediaPortalDirector(seed: 9)
        let seen = play(reading(.calling), for: 2, from: 0, isDark: isDark, director: &director, in: room)
        #expect(seen.contains { gap($0, ground(isDark)) > 0.45 })
        #expect(gap(seen[(height - 3) * width + 4], ground(isDark)) < 0.06)
    }

    /// The client draws the same picture in the same place next, and nothing may be seen to change.
    @Test(arguments: [true, false]) func aPictureThatCameThroughIsThatPictureToThePixel(isDark: Bool) throws {
        let room = try #require(MediaPortalDarkroom(width: width, height: height))
        var director = MediaPortalDirector(seed: 9)
        let frame = MediaRect(x: 0, y: 40, width: 210, height: 315)
        _ = play(reading(.painting), for: 0.5, from: 0, isDark: isDark, director: &director, in: room)
        let left = CGColor(srgbRed: 0.8, green: 0.2, blue: 0.1, alpha: 1), right = CGColor(srgbRed: 0.1, green: 0.3, blue: 0.7, alpha: 1)
        room.renderer.finish(MediaPortalPicture(try halves(left, right), side: 512, shrinks: true))
        director.land(at: 0.5)
        let seen = play(
            reading(.holding, frame: frame, corner: 0), for: MediaPortalLanding.done + 1.5, from: 0.5, isDark: isDark,
            director: &director, in: room)
        for y in [60, 200, 340] {
            #expect(gap(seen[y * width + 40], MediaInk(red: 0.8, green: 0.2, blue: 0.1)) < 0.02)
            #expect(gap(seen[y * width + 170], MediaInk(red: 0.1, green: 0.3, blue: 0.7)) < 0.02)
        }
    }

    /// Colour that lies at the edge of the screen when a render sets out used to be drawn into a band across it.
    @Test func nothingIsDrawnInFromBeyondTheScreen() throws {
        let room = try #require(MediaPortalDarkroom(width: width, height: height))
        var director = MediaPortalDirector(seed: 9)
        let whole = MediaRect(x: 0, y: 60, width: 210, height: 210)
        _ = play(reading(.framed, frame: whole), for: 2, from: 0, isDark: true, director: &director, in: room)
        let seen = play(reading(.summoning, frame: whole), for: 0.3, from: 2, isDark: true, director: &director, in: room)
        let edge = (120...200).map { gap(seen[$0 * width + 2], ground(true)) }.sorted()
        #expect(edge[edge.count / 2] < 0.55)
    }
}
