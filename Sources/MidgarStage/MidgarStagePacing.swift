import Foundation

/// How fast a stage asks the display to show its frames.
public enum MidgarStagePace: Sendable, Equatable {
    /// Nothing moves fast: 30 frames a second, which divides both 60 and 120.
    case rest
    /// Slow, steady motion, such as a picture that drifts: 60 frames a second on every display.
    case calm
    /// Fast motion: the display's fastest rate, 120 on a ProMotion display.
    case full
}

/// How evenly a stage's frames reached the screen, counted from the display link's own timestamps, so a run on a
/// real device can say whether it held the display's rate instead of leaving that to an impression.
public struct MidgarStagePacing: Equatable, Sendable {
    /// Frames counted since the last ``restart()``.
    public private(set) var frames = 0
    /// Frames that followed the one before them by more than a frame and a quarter at the rate asked for, which
    /// counts a dropped frame and also every frame of a display that settled on a slower rate.
    public private(set) var lateFrames = 0
    /// The longest gap between two frames, in seconds.
    public private(set) var longestGap: Double = 0
    /// The time the counted frames span, in seconds.
    public private(set) var seconds: Double = 0
    /// The late frames in each quarter second since the count began, so a run can tell a stumble at the start
    /// from one spread over the whole stretch.
    public private(set) var lateByQuarter: [Int] = []
    /// The first gaps between frames, in milliseconds, which is where a display still climbing to its rate shows.
    public private(set) var firstGaps: [Double] = []
    /// How many frames in a row, up to the latest, arrived on time. A display that has reached the rate asked for
    /// shows as a run of them.
    public private(set) var onTimeRun = 0
    /// The first late frames, each as its moment in seconds and its gap in milliseconds, which tells one dropped
    /// frame (two frames' gap) from a display that settled on a slower rate (a steady gap in between).
    public private(set) var lateDetail: [String] = []
    private var last: Double?

    private static let lateFramesDetailed = 24
    private static let quartersKept = 16
    private static let gapsKept = 30

    public init() {}

    /// Counts a frame the display link dated `timestamp` while it was asked for `rate` frames a second.
    public mutating func note(timestamp: Double, rate: Double) {
        defer { last = timestamp }
        frames += 1
        guard let last, rate > 0 else { return }
        let gap = timestamp - last
        seconds += gap
        longestGap = max(longestGap, gap)
        if firstGaps.count < Self.gapsKept { firstGaps.append(gap * 1000) }
        guard gap > 1.25 / rate else {
            onTimeRun += 1
            return
        }
        onTimeRun = 0
        lateFrames += 1
        if lateDetail.count < Self.lateFramesDetailed { lateDetail.append(String(format: "%.2f:%.1f", seconds, gap * 1000)) }
        let quarter = Int(seconds * 4)
        guard quarter < Self.quartersKept else { return }
        while lateByQuarter.count <= quarter { lateByQuarter.append(0) }
        lateByQuarter[quarter] += 1
    }

    /// Starts a new count, as when the rate asked for changes: the gap across the change belongs to neither.
    public mutating func restart() {
        self = MidgarStagePacing()
    }

    /// The rate the counted frames arrived at.
    public var framesPerSecond: Double {
        seconds > 0 ? Double(frames - 1) / seconds : 0
    }

    /// One line for the log: the rate reached against the rate asked for, the late frames, the longest gap, and
    /// the late frames quarter second by quarter second.
    public func summary(rate: Double) -> String {
        let line = String(
            format: "%.1f fps of %.0f asked, %d frames in %.2f s, %d late, longest gap %.1f ms",
            framesPerSecond, rate, frames, seconds, lateFrames, longestGap * 1000
        )
        guard !lateByQuarter.isEmpty else { return line }
        return line + ", late by quarter second " + lateByQuarter.map(String.init).joined(separator: " ")
    }

    /// The first gaps between frames, for the log.
    public var firstGapsLine: String {
        firstGaps.map { String(format: "%.1f", $0) }.joined(separator: " ")
    }
}
