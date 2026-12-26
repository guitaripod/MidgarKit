#if canImport(Metal) && canImport(QuartzCore)
import Foundation
import Metal
import MidgarCore
import QuartzCore

/// What a ring's stage draws. The stage calls it on its drawing thread while the view hands it looks and turns from the main thread, so the director sits behind one lock.
///
/// The renderer is built off the main thread and handed over when it is ready, so opening a page never waits for a pipeline; until then nothing is presented.
///
/// Safe to share between threads: every stored value is read and written with `lock` held.
final class MidgarRingScene: MidgarStageScene, @unchecked Sendable {
    private let lock = NSLock()
    private var director: MidgarRingDirector
    private var renderer: MidgarRingRenderer?
    private var drawn = 0

    init(_ director: MidgarRingDirector) {
        self.director = director
    }

    func attach(_ renderer: MidgarRingRenderer) {
        lock.withLock { self.renderer = renderer }
    }

    /// Changes what the ring does from the next frame on.
    func direct(_ change: @Sendable (inout MidgarRingDirector) -> Void) {
        lock.withLock { change(&director) }
    }

    var frame: MidgarRingFrame {
        lock.withLock { director.frame }
    }

    /// How many pictures have reached the screen.
    var pictures: Int {
        lock.withLock { drawn }
    }

    func draw(_ tick: MidgarStageTick, to drawable: CAMetalDrawable) {
        let (renderer, frame) = lock.withLock {
            guard renderer != nil else { return (MidgarRingRenderer?.none, director.frame) }
            director.move(to: tick.time)
            drawn += 1
            return (self.renderer, director.frame)
        }
        guard let buffer = renderer?.encode(frame, to: drawable.texture) else {
            return
        }
        buffer.present(drawable)
        buffer.commit()
    }

    func isAtRest(at time: Double) -> Bool {
        pace(at: time) == .rest
    }

    func pace(at time: Double) -> MidgarStagePace {
        lock.withLock { director.pace }
    }
}
#endif
