/// How often an animation, a display link or a Metal view asks the display to draw, named for what moves rather than by a
/// number.
///
/// Every tier is one rate and never a range. Asked for 60 to 120, a ProMotion iPhone settles on 80 as soon as anything else
/// animates, and what names no rate at all is shown at whatever the system picks: 48 Hz on an iPhone Air where an iPad Pro
/// gives 120. `midgar arch check` (R15) holds every app to this type:
///
///     spring.preferredFrameRateRange = MidgarFrameRate.motion.range()
///     link.preferredFrameRateRange = MidgarFrameRate.motion.range(on: view)
///     metalView.preferredFramesPerSecond = MidgarFrameRate.ambient.framesPerSecond()
///
/// An iPhone gives more than 60 only to an app whose Info.plist sets `CADisableMinimumFrameDurationOnPhone`.
public enum MidgarFrameRate: String, CaseIterable, Sendable {
    /// What follows or answers a finger, scrolls, or crosses the screen once: the display's fastest.
    case motion
    /// What keeps moving while it is looked at, such as a marquee, a shimmer or a turning globe: 60.
    case drift
    /// A slow pulse or glow nobody follows with their eyes: 30, which divides both 60 and 120. Running such motion at full
    /// rate warms a phone for nothing.
    case ambient
    /// A level or a progress bar that steps: 15.
    case meter
    /// Work spread over frames, or a probe that watches them, which must neither raise nor lower the display's rate.
    case follow

    /// The one rate asked for on a display whose fastest is `fastest`; zero leaves the choice to the display.
    public func hertz(fastest: Float) -> Float {
        switch self {
        case .motion: fastest
        case .drift: min(60, fastest)
        case .ambient: min(30, fastest)
        case .meter: min(15, fastest)
        case .follow: 0
        }
    }
}
