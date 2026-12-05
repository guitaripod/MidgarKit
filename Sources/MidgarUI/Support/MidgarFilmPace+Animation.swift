import MidgarCore
import SwiftUI

extension View {
    /// Slows the animations that reach this view from `withAnimation` to the pace a recording asked for
    /// (`MidgarFilmPace`), delays included. An `.animation(_:value:)` inside it sets its own animation and keeps life
    /// speed. It belongs on the app's root view and changes nothing at life speed.
    public func midgarFilmPace() -> some View {
        transaction { transaction in
            guard MidgarFilmPace.isSlowed else { return }
            transaction.animation = transaction.animation?.speed(1 / MidgarFilmPace.factor)
        }
    }
}

extension Animation {
    /// This animation at the pace a recording asked for (`MidgarFilmPace`), for an `.animation(_:value:)`, which
    /// sets its own animation and so is not slowed by `midgarFilmPace()` above it. Unchanged at life speed.
    public var midgarFilmPaced: Animation {
        MidgarFilmPace.isSlowed ? speed(1 / MidgarFilmPace.factor) : self
    }
}

#if canImport(UIKit) && !os(watchOS)
import QuartzCore
import UIKit

extension MidgarFilmPace {
    /// Slows everything Core Animation times, in every window the app shows from now on, to the pace a recording
    /// asked for: fades, pushes, sheets and springs. Call it once at launch, before the first window; it does
    /// nothing at life speed.
    @MainActor
    public static func slowWindows() {
        guard isSlowed else { return }
        MidgarFilmWindowWatch.shared.start()
    }
}

/// Hears of each window as it comes on screen and slows its layer's clock.
@MainActor
private final class MidgarFilmWindowWatch: NSObject {
    static let shared = MidgarFilmWindowWatch()

    private var isWatching = false

    func start() {
        guard !isWatching else { return }
        isWatching = true
        NotificationCenter.default.addObserver(self, selector: #selector(windowCameOnScreen(_:)), name: UIWindow.didBecomeVisibleNotification, object: nil)
    }

    @objc private func windowCameOnScreen(_ note: Notification) {
        guard let window = note.object as? UIWindow else { return }
        slow(window.layer)
    }

    /// Changes the layer's speed without moving its clock, so an animation already running on it carries on from
    /// where it is instead of jumping.
    private func slow(_ layer: CALayer) {
        let speed = Float(1 / MidgarFilmPace.factor)
        guard layer.speed != speed else { return }
        let wallClock = CACurrentMediaTime()
        let outside = layer.superlayer?.convertTime(wallClock, from: nil) ?? wallClock
        let inside = layer.convertTime(wallClock, from: nil)
        layer.beginTime = outside
        layer.timeOffset = inside
        layer.speed = speed
    }
}
#endif
