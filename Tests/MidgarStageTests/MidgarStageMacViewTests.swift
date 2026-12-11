#if os(macOS)
import AppKit
import Metal
import QuartzCore
import Testing
@testable import MidgarStage

@MainActor
@Suite("Mac stage view")
struct MidgarStageMacViewTests {
    /// A scene that draws nothing and always rests.
    final class BlankScene: MidgarStageScene, @unchecked Sendable {
        func draw(_ tick: MidgarStageTick, to drawable: CAMetalDrawable) {}
        func isAtRest(at time: Double) -> Bool { true }
    }

    @Test func hostsAnySceneAndLeavesTheEventsToItsHolder() throws {
        let view = MidgarStageMacView(label: "Test stage") { _, _ in BlankScene() }
        #expect(view.isRunning == (MTLCreateSystemDefaultDevice() != nil))
        #expect(view.hitTest(NSPoint(x: 1, y: 1)) == nil)
        view.frame = NSRect(x: 0, y: 0, width: 100, height: 50)
        view.layout()
        #expect(view.metalLayer.drawableSize == CGSize(width: 200, height: 100))
        #expect(view.metalLayer.pixelFormat == .bgra8Unorm_srgb)
    }
}
#endif
