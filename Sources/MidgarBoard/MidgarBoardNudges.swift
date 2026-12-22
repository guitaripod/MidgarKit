import Foundation

/// When the board may speak up by itself after a screenshot. It asks rarely, and hardly ever once it was turned down twice: at most once in two weeks, and after two refusals in a row not for ninety days.
public struct MidgarBoardNudges: Codable, Sendable, Hashable {
    static let pause: TimeInterval = 14 * 86_400
    static let longPause: TimeInterval = 90 * 86_400
    static let patience = 2

    public enum Outcome: Sendable {
        case taken
        /// The person closed it or let it run out.
        case turnedDown
        /// It went away for a reason that says nothing about the person, such as the app leaving the screen.
        case interrupted
    }

    var shownAt: Date?
    var turnedDown = 0

    public init() {}

    func mayShow(at date: Date) -> Bool {
        guard let shownAt else {
            return true
        }
        let elapsed = date.timeIntervalSince(shownAt)
        return elapsed < 0 || elapsed >= (turnedDown >= Self.patience ? Self.longPause : Self.pause)
    }

    /// Notes that it was shown. The refusals that earned a long pause are forgotten once that pause is over.
    mutating func show(at date: Date) {
        if turnedDown >= Self.patience {
            turnedDown = 0
        }
        shownAt = date
    }

    mutating func end(_ outcome: Outcome) {
        switch outcome {
        case .taken:
            turnedDown = 0
        case .turnedDown:
            turnedDown += 1
        case .interrupted:
            break
        }
    }
}
