#if canImport(Metal) && canImport(QuartzCore)
import CoreGraphics
import Metal
import QuartzCore

/// One frame a stage asks its scene for.
public struct MidgarStageTick: Sendable, Equatable {
    /// Seconds since the stage's first frame, on the display's clock and at the pace a recording asked for
    /// (`MidgarFilmPace`). Every frame is worked out from this alone, so a frame the display dropped leaves no
    /// trace in the next one.
    public let time: Double
    /// When the frame will be on screen, on the clock `CACurrentMediaTime` reads. A scene that follows something outside
    /// the app's own time, such as the music that plays, works its frame out from this.
    public let shownAt: Double
    /// How many frames in a row, up to this one, reached the screen on time. A display still climbing to its
    /// rate, as in the first half second after an app's first frame, shows a short run; a scene can hold its fast
    /// motion until the run is long enough.
    public let onTimeRun: Int
    /// The fastest rate the screen can show: 120 on a ProMotion display, 60 elsewhere.
    public let fastestRate: Double

    public init(time: Double, shownAt: Double = 0, onTimeRun: Int, fastestRate: Double) {
        self.time = time
        self.shownAt = shownAt
        self.onTimeRun = onTimeRun
        self.fastestRate = fastestRate
    }
}

/// What a ``MidgarStageView`` draws. The stage calls it on a drawing thread of its own, one frame at a time and
/// never two at once, so a scene needs a lock only for what the main thread hands it while it draws.
public protocol MidgarStageScene: AnyObject, Sendable {
    /// Draws the frame for `tick` into `drawable` and presents it, through a command buffer of its own.
    func draw(_ tick: MidgarStageTick, to drawable: CAMetalDrawable)

    /// Whether nothing moves fast at `time`, where the stage asks the display for its resting rate.
    func isAtRest(at time: Double) -> Bool

    /// The rate the scene needs at `time`. Unless a scene says otherwise it is the fastest rate while it moves and
    /// the resting one when ``isAtRest(at:)`` is true.
    func pace(at time: Double) -> MidgarStagePace

    /// The name of the part of the scene at `time`, such as "drift" or "flight". The stage logs the pacing of each
    /// part on its own, so a scene can tell a stumble while the display settles from one in its fast motion.
    func phase(at time: Double) -> String

    /// The share of the screen's pixels, along each edge, to draw at `time`: 1 is every pixel. A scene whose
    /// costly part only lasts a while can draw that part smaller.
    func renderScale(at time: Double) -> CGFloat
}

extension MidgarStageScene {
    public func renderScale(at time: Double) -> CGFloat { 1 }
    public func pace(at time: Double) -> MidgarStagePace { isAtRest(at: time) ? .rest : .full }
    public func phase(at time: Double) -> String { "" }
}
#endif
