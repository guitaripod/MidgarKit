#if os(macOS) || os(iOS) || os(tvOS)
import Metal
import QuartzCore
import Testing
@testable import MidgarStage

@MainActor
struct MidgarStageLoopTests {
    /// A scene that never rests and draws nothing. Safe to share: it holds nothing.
    private final class Still: MidgarStageScene, @unchecked Sendable {
        func isAtRest(at time: Double) -> Bool { false }
        func draw(_ tick: MidgarStageTick, to drawable: CAMetalDrawable) {}
    }

    /// The layer holds three pictures as large as the screen, so a stage that stays behind costs more than everything else
    /// an app shows.
    @Test(arguments: [false, true]) func aStageThatStoppedLeavesNothingBehind(isHeld: Bool) async throws {
        weak var loop: MidgarStageLoop?
        weak var layer: CAMetalLayer?
        do {
            let drawn = CAMetalLayer(), made = MidgarStageLoop(scene: Still(), layer: drawn, fastestRate: 60, label: "Test")
            drawn.device = MTLCreateSystemDefaultDevice()
            (loop, layer) = (made, drawn)
            made.start()
            made.resize(to: CGSize(width: 64, height: 64))
            try await Task.sleep(for: .seconds(0.3))
            if isHeld { made.setPaused(true) }
            try await Task.sleep(for: .seconds(0.3))
            made.stop()
        }
        for _ in 0..<40 where loop != nil || layer != nil { try await Task.sleep(for: .seconds(0.05)) }
        #expect(loop == nil)
        #expect(layer == nil)
    }
}
#endif
