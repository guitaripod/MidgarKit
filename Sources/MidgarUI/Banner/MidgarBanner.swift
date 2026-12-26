import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A few words at the top of the app: a mark, a title, a line under it, at most one action and a close button. It takes nothing away from the app underneath: touches beside it go through, and it leaves by itself.
@MainActor
package struct MidgarBanner: Identifiable {
    #if canImport(UIKit)
    package typealias Picture = UIImage
    #elseif canImport(AppKit)
    package typealias Picture = NSImage
    #endif

    /// What stands before the words.
    package enum Mark {
        /// An SF Symbol, in the theme's success colour when the banner brings good news and in its accent otherwise.
        case symbol(String, isGoodNews: Bool = false)
        /// A small picture, such as the screenshot the banner is about.
        case picture(Picture)
    }

    /// What the person can do about it.
    package struct Action {
        package let title: String
        package let perform: @MainActor () -> Void

        package init(title: String, perform: @escaping @MainActor () -> Void) {
            self.title = title
            self.perform = perform
        }
    }

    /// How a banner left.
    package enum End: Sendable {
        case acted
        /// The person closed it.
        case closed
        /// Its time ran out.
        case faded
        /// The app took it back.
        case withdrawn
    }

    package let id: UUID
    package let mark: Mark
    package let title: String
    package let message: String
    package let action: Action?
    /// How many seconds it stays when nobody touches it.
    package let lifetime: TimeInterval
    package let onEnd: @MainActor (End) -> Void

    package init(
        id: UUID = UUID(),
        mark: Mark,
        title: String,
        message: String,
        action: Action? = nil,
        lifetime: TimeInterval,
        onEnd: @escaping @MainActor (End) -> Void = { _ in }
    ) {
        self.id = id
        self.mark = mark
        self.title = title
        self.message = message
        self.action = action
        self.lifetime = lifetime
        self.onEnd = onEnd
    }
}

/// Shows banners, one at a time.
@MainActor
package enum MidgarBannerPresenter {
    /// How long a banner waits after the app comes to the front, so it does not land in the middle of the launch.
    package static let settleDelay: Duration = .milliseconds(1_200)
    /// How long it waits for the app to come to the front at all before it gives up until the next time.
    static let activationWait: Duration = .seconds(60)

    /// Whether the app is in front, waiting for `notification` until `wait` (``activationWait`` unless a test says otherwise) has passed. The wait ends on time even when the notification never comes, so a banner chosen for an app left in the background is dropped rather than shown long after.
    static func waitForFront(after notification: Notification.Name, within wait: Duration = activationWait, isFront: @escaping @MainActor @Sendable () -> Bool) async -> Bool {
        if isFront() {
            return true
        }
        let watch = Task { @MainActor in
            for await _ in NotificationCenter.default.notifications(named: notification) {
                if isFront() {
                    return true
                }
            }
            return false
        }
        let deadline = Task {
            try? await Task.sleep(for: wait)
            watch.cancel()
        }
        let front = await watch.value
        deadline.cancel()
        return front
    }
}

/// Counts down a banner's time on screen. Whoever is busy with the banner holds it, and once nobody is the time starts again from the beginning. A person who hears the screen or works it with a switch gets all the time they need: for them it never runs out.
@MainActor
package final class MidgarBannerTimer {
    /// What shows that someone is busy with the banner.
    package enum Hold: Hashable {
        case touch, pointer, focus
    }

    private let lifetime: Duration
    private let isUnhurried: @MainActor () -> Bool
    private let onEnd: @MainActor () -> Void
    private var holds: Set<Hold> = []
    private var countdown: Task<Void, Never>?

    package init(lifetime: Duration, isUnhurried: @escaping @MainActor () -> Bool, onEnd: @escaping @MainActor () -> Void) {
        self.lifetime = lifetime
        self.isUnhurried = isUnhurried
        self.onEnd = onEnd
    }

    deinit {
        countdown?.cancel()
    }

    package func start() {
        stop()
        guard holds.isEmpty else {
            return
        }
        countdown = Task { [weak self, lifetime] in
            try? await Task.sleep(for: lifetime)
            guard !Task.isCancelled else {
                return
            }
            self?.runOut()
        }
    }

    package func stop() {
        countdown?.cancel()
        countdown = nil
    }

    package func hold(_ hold: Hold, _ isOn: Bool) {
        guard holds.contains(hold) != isOn else {
            return
        }
        if isOn {
            holds.insert(hold)
            stop()
        } else {
            holds.remove(hold)
            start()
        }
    }

    /// The time is up. Someone who began to use the screen reader since then keeps the banner until they close it, or for one more turn once they stop.
    private func runOut() {
        guard !isUnhurried() else {
            start()
            return
        }
        onEnd()
    }
}
