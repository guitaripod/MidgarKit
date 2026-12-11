import Foundation
import MidgarCore

/// What the person feels at a moment the app reports, which is why the moment is a good one to ask at. `docs/review-moments.md` in the monorepo has the evidence behind each and every app's moments.
public enum MidgarReviewMomentKind: String, Sendable, CaseIterable {
    /// Something vast or beautiful just held them: a tour that ends on a nebula, a year of music played back. Awe makes people more generous to others.
    case awe
    /// They made something of their own: art painted, a playlist built, a poster finished. People value what they made above the same thing made for them.
    case creation
    /// They did something well: a run at 70 % or better, a test passed, an answer right. The competence they feel is credited to the app that let them feel it.
    case mastery
    /// They finished what they came to do: an invoice delivered, a menu read, a session done. A finished task is the natural pause, the one moment an ask interrupts nothing.
    case completion
    /// They shared something from the app with someone. Having just vouched for it in front of others, people rate in line with what they said.
    case advocacy
    /// They found or were given something new: a Dex entry, a reading, a level reached.
    case discovery
    /// They chose to keep something the app gave them: a picture saved to Photos, a playlist added to their library.
    case keep

    /// The same kind in the closed set the `review.ask` signal carries.
    var signal: MidgarSignal.ReviewAskMoment {
        MidgarSignal.ReviewAskMoment(rawValue: rawValue) ?? .completion
    }
}

/// How much a moment carries in its own app. Each app ranks its moments: its peak is the reason people open it.
public enum MidgarReviewMomentStrength: Int, Sendable, CaseIterable, Comparable {
    /// Adds to a good stretch of use but never carries an ask.
    case minor
    /// Carries an ask when another moment came in the ``MidgarReviewPolicy/momentumMinutes`` before it, so the visit is already going well.
    case good
    /// Carries an ask by itself.
    case peak

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// A good moment, reported when its episode is over, never in the middle of it: once the tour's last stop is dismissed, not when the tour starts; once the share sheet says it was sent, not when it opens. People judge an experience mostly by its best moment and by how it ended, so the end of a peak is when an ask finds them at their best.
public struct MidgarReviewMoment: Sendable, Equatable {
    public let kind: MidgarReviewMomentKind
    public let strength: MidgarReviewMomentStrength

    public init(_ kind: MidgarReviewMomentKind, _ strength: MidgarReviewMomentStrength) {
        self.kind = kind
        self.strength = strength
    }

    /// The app's best moment, which carries an ask by itself.
    public static func peak(_ kind: MidgarReviewMomentKind) -> MidgarReviewMoment {
        MidgarReviewMoment(kind, .peak)
    }

    /// A real success, which carries an ask when the visit already had another moment.
    public static func good(_ kind: MidgarReviewMomentKind) -> MidgarReviewMoment {
        MidgarReviewMoment(kind, .good)
    }

    /// A small success that only adds to the visit's momentum.
    public static func minor(_ kind: MidgarReviewMomentKind) -> MidgarReviewMoment {
        MidgarReviewMoment(kind, .minor)
    }

    /// The strength in the closed set the `review.ask` signal carries. Only good and peak moments ever ask.
    var signalStrength: MidgarSignal.ReviewAskStrength {
        strength == .peak ? .peak : .good
    }
}
