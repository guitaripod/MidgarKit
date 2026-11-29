import Foundation

/// How many times slower than life an app runs while a demo video or an App Store preview is recorded.
///
/// A recording made at life speed repeats a frame wherever the recorder or the simulator misses one, and the video
/// stutters there. An app slowed four times and recorded at 60 frames a second is sampled 240 times for each of
/// its own seconds, so the take played back four times faster has a frame of its own for every frame of the video.
///
/// A debug build launched with `MIDGAR_FILM_SLOW=<times>` in its environment runs at that pace; a release build
/// never does. `slowWindows()` in MidgarUI slows what Core Animation times and `View.midgarFilmPace()` what SwiftUI
/// animates with `withAnimation`. What an app times itself goes through `appTime(_:)`, for a clock it draws from,
/// or `stretched(_:)`, for a wait. A scroll's momentum and video playback keep life speed. The recording steps are
/// in `ops/runbooks/screenshots-and-previews.md`.
public enum MidgarFilmPace {
    /// 1 at life speed, which is every release build and every launch that did not ask for a pace.
    public static let factor: Double = {
        #if DEBUG
        factor(in: ProcessInfo.processInfo.environment)
        #else
        1
        #endif
    }()

    public static var isSlowed: Bool { factor > 1 }

    /// How much of the app's time passes in `seconds` on the wall clock: what a clock the app draws from reads.
    public static func appTime(_ seconds: TimeInterval) -> TimeInterval {
        seconds / factor
    }

    /// How long to wait on the wall clock for `seconds` of the app's time to pass.
    public static func stretched(_ seconds: TimeInterval) -> TimeInterval {
        seconds * factor
    }

    /// How long to wait on the wall clock for `duration` of the app's time to pass.
    public static func stretched(_ duration: Duration) -> Duration {
        duration * factor
    }

    /// The pace `MIDGAR_FILM_SLOW` asks for. Only a whole number of times from 2 to 16 counts, because a whole
    /// number is what lets the take be played back on exact frames; anything else is life speed.
    static func factor(in environment: [String: String]) -> Double {
        guard let times = environment["MIDGAR_FILM_SLOW"].flatMap(Int.init), (2...16).contains(times) else { return 1 }
        return Double(times)
    }
}
