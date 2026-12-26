#if os(macOS)
import CoreGraphics
import Foundation
import Metal
import Testing
@testable import MidgarStage

/// One lap of a ring as raw pictures, for the page where a friend opens a pass. It runs only when `MIDGAR_RING_LAP` names the file or pipe to write to; `scripts/ring-lap.sh` makes the films from it.
@Suite("Ring film", .enabled(if: MTLCreateSystemDefaultDevice() != nil && ProcessInfo.processInfo.environment["MIDGAR_RING_LAP"] != nil))
struct MidgarRingFilmTests {
    private static let rate = 60

    private func number(_ name: String, or usual: Int) -> Int {
        ProcessInfo.processInfo.environment[name].flatMap { Int($0) } ?? usual
    }

    @Test("a lap is written, picture by picture, and closes on itself")
    func writesALap() throws {
        let path = try #require(ProcessInfo.processInfo.environment["MIDGAR_RING_LAP"])
        let colour = MidgarHeroColor(hex: UInt32(ProcessInfo.processInfo.environment["MIDGAR_RING_COLOUR"] ?? "", radix: 16) ?? 0x4F7BFF)
        let width = number("MIDGAR_RING_WIDTH", or: 1_440), height = number("MIDGAR_RING_HEIGHT", or: 1_172)
        let device = try #require(MTLCreateSystemDefaultDevice())
        let renderer = try MidgarRingRenderer(device: device, pixelFormat: .bgra8Unorm, detail: .page)
        var director = MidgarRingDirector(MidgarRingLook(own: colour, hasRoom: true))
        let settled = Int(MidgarRingDirector.lap) * Self.rate
        for tick in 0..<settled {
            director.move(to: Double(tick) / Double(Self.rate))
        }
        let file = try #require(FileHandle(forWritingAtPath: path))
        for tick in settled..<(settled * 2) {
            director.move(to: Double(tick) / Double(Self.rate))
            let image = try #require(renderer.snapshot(director.frame, width: width, height: height))
            try file.write(contentsOf: try #require(image.dataProvider?.data) as Data)
        }
        try file.close()
        director.move(to: Double(settled * 2) / Double(Self.rate))
        #expect(abs(director.phase - MidgarRingDirector.stillPhase) < 0.01)
    }
}
#endif
