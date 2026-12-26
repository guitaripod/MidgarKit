import Foundation

/// The calendar periods an install reports itself active in, once each. Summing one period's `app.active` counts over
/// the days of that period gives the distinct active installs of the period, with no identifier sent: an install sends
/// `week` on the first day it is active in a week and never again that week.
public enum MidgarActivePeriod: String, CaseIterable, Sendable {
    case day
    case week
    case month
}

extension MidgarSignals {
    /// Sends `app.active` for the current UTC day, week and month, remembers the day for the stories that look back on use, and queues the stories whose wait is over. The uniqueness the registry gives the event keeps each period to one send per install, so the server's daily counts add up to daily, weekly and monthly active installs.
    /// ``followForeground()`` calls it each time the app comes to the front. Nothing is sent or remembered while the kill switch is on or usage counts are off.
    public func noteActive() {
        for period in MidgarSignal.Period.allCases {
            send(.appActive(period: period))
        }
        noteActiveContext()
        releaseDueStories()
    }

    /// Follows the app in and out of the foreground for as long as the instance lives. Coming to the front, by launch or by return, counts the install active (``noteActive()``) and offers a crash reply (``offerCrashReply()``); leaving sends what is queued (``sendBeforeSuspension()``). A launch the system makes on its own, for a background refresh, a silent push or a change of place, never reaches the front, so it does not count as someone opening the app.
    nonisolated func followForeground() {
        let front = MidgarForegroundObserver { [weak self] in
            Task {
                await self?.noteActive()
                await self?.offerCrashReply()
            }
        }
        let background = MidgarForegroundObserver(name: MidgarForegroundObserver.backgroundName) { [weak self] in
            self?.sendBeforeSuspension()
        }
        Task {
            await retain(front)
            await retain(background)
        }
    }

    /// Sends what is queued as the app leaves the foreground, and on every platform that suspends an app there asks the system for the time to finish. Without it the events of a visit shorter than the next timer wait for the next one, and those of a person who never comes back are never sent.
    ///
    /// The system runs the block on a thread of its own and keeps the app awake until it returns, so the block waits for the flush; when the time runs out it calls the block again, which ends the wait and leaves the events on disk.
    nonisolated func sendBeforeSuspension() {
        #if canImport(Darwin) && !os(macOS)
        let finished = DispatchSemaphore(value: 0)
        ProcessInfo.processInfo.performExpiringActivity(withReason: "Midgar usage counts") { [weak self] expired in
            guard !expired, let self else {
                finished.signal()
                return
            }
            Task {
                await self.flush()
                finished.signal()
            }
            finished.wait()
        }
        #else
        Task { await flush() }
        #endif
    }
}

/// Calls back when the app comes to the front, or, given ``backgroundName``, when it leaves the foreground. The notification is named by its raw value so MidgarCore never
/// imports UIKit or AppKit. The only stored property is an immutable observer token that is only removed in `deinit`,
/// which is what makes the unchecked conformance sound.
package final class MidgarForegroundObserver: @unchecked Sendable {
    private let token: any NSObjectProtocol

    package init(name: Notification.Name = MidgarForegroundObserver.name, perform: @escaping @Sendable () -> Void) {
        token = NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in
            perform()
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(token)
    }

    package static var name: Notification.Name {
        #if os(macOS)
        Notification.Name("NSApplicationDidBecomeActiveNotification")
        #else
        Notification.Name("UIApplicationDidBecomeActiveNotification")
        #endif
    }

    package static var backgroundName: Notification.Name {
        #if os(macOS)
        Notification.Name("NSApplicationDidResignActiveNotification")
        #else
        Notification.Name("UIApplicationDidEnterBackgroundNotification")
        #endif
    }
}
