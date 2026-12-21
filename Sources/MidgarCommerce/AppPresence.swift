import Foundation

/// Whether a failed request says anything about the server, judged by whether the app stayed in front of the person
/// while it ran. iOS suspends an app it woke in the background (a silent push, a background refresh) seconds later, and
/// a request in flight then ends as a timeout or a lost connection that only says the app was asleep; a launch made in
/// the background never becomes active, and one the person brings forward announces itself by entering the foreground.
/// So a failure counts only when the app is active now and neither left the foreground nor came into it since the
/// request began. A Mac app keeps its network when it is not in front, so there every failure counts. The notifications
/// are named by their raw values so MidgarCommerce never imports UIKit or AppKit; the observer tokens are only removed in
/// `deinit` and the counts are read and written under the lock, which is what makes the unchecked conformance sound.
final class AppPresence: @unchecked Sendable {
    struct Mark: Sendable, Equatable {
        let moves: Int
    }

    static let becameActive = Notification.Name("UIApplicationDidBecomeActiveNotification")
    static let resignedActive = Notification.Name("UIApplicationWillResignActiveNotification")
    static let enteringForeground = Notification.Name("UIApplicationWillEnterForegroundNotification")

    /// Whether this platform suspends an app it is not showing.
    static var gatesByDefault: Bool {
        #if os(macOS)
        false
        #else
        true
        #endif
    }

    private let lock = NSLock()
    private let gates: Bool
    private let center: NotificationCenter
    private var tokens: [any NSObjectProtocol] = []
    private var isActive = false
    private var moves = 0

    init(gates: Bool, center: NotificationCenter = .default) {
        self.gates = gates
        self.center = center
        guard gates else {
            return
        }
        tokens = [
            center.addObserver(forName: Self.becameActive, object: nil, queue: nil) { [weak self] _ in
                self?.update { $0.isActive = true }
            },
            center.addObserver(forName: Self.resignedActive, object: nil, queue: nil) { [weak self] _ in
                self?.update {
                    $0.isActive = false
                    $0.moves += 1
                }
            },
            center.addObserver(forName: Self.enteringForeground, object: nil, queue: nil) { [weak self] _ in
                self?.update { $0.moves += 1 }
            },
        ]
    }

    deinit {
        tokens.forEach(center.removeObserver)
    }

    /// Taken when a request begins.
    func mark() -> Mark {
        lock.withLock { Mark(moves: moves) }
    }

    /// Whether a request that began at `mark` and failed now failed with the app in front all along.
    func stayedInFront(since mark: Mark) -> Bool {
        guard gates else {
            return true
        }
        return lock.withLock { isActive && moves == mark.moves }
    }

    private func update(_ change: (AppPresence) -> Void) {
        lock.withLock { change(self) }
    }
}
