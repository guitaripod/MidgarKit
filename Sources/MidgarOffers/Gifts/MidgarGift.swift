import Foundation

/// The app, paid for by one person and had for good by another, from the purchase to the friend who opened it.
///
/// It never says who the friend is. ``label`` is what the giver wrote on it, and only their own phone knows that.
public struct MidgarGift: Sendable, Equatable, Codable, Identifiable {
    public enum State: String, Sendable, Codable, CaseIterable {
        /// It waits for the friend to open it.
        case waiting
        /// It is the friend's now.
        case opened
        /// The App Store gave the money back, so it opens nothing.
        case refunded
    }

    /// `gift-` and the App Store's number of the payment.
    public let id: String
    public let entitlement: String
    public var state: State
    public let madeAt: Date
    public let openedAt: Date?
    /// Who it is for, as the giver wrote it on this phone.
    public internal(set) var label: String?
    /// Where the friend taps, while the gift waits.
    public internal(set) var link: URL?

    package init(id: String, entitlement: String, state: State, madeAt: Date, openedAt: Date? = nil, label: String? = nil, link: URL? = nil) {
        self.id = id
        self.entitlement = entitlement
        self.state = state
        self.madeAt = madeAt
        self.openedAt = openedAt
        self.label = label
        self.link = link
    }
}

/// Something this person has because someone gave it to them.
public struct MidgarGiftReceived: Sendable, Equatable, Codable {
    public let entitlement: String
    public let at: Date
    /// The giver's name, on the phone that opened the gift.
    public internal(set) var giver: String?

    package init(entitlement: String, at: Date, giver: String? = nil) {
        self.entitlement = entitlement
        self.at = at
        self.giver = giver
    }
}

/// What this person gave and was given in this app.
public struct MidgarGiftStanding: Sendable, Equatable, Codable {
    /// The newest first.
    public var given: [MidgarGift] = []
    public var received: [MidgarGiftReceived] = []

    package init(given: [MidgarGift] = [], received: [MidgarGiftReceived] = []) {
        self.given = given
        self.received = received
    }

    public var waiting: Int {
        given.filter { $0.state == .waiting }.count
    }

    public var opened: Int {
        given.filter { $0.state == .opened }.count
    }
}

/// A gift somebody sent this person, waiting for their answer.
public struct MidgarGiftInvitation: Sendable, Equatable, Codable {
    public let token: String
    /// The giver's name, as they wrote it into the link. It never reaches a server.
    public let giver: String?
    /// Whether they pay for what it opens now, by the month or the year. The gift does not end that; only they can.
    public internal(set) var isSubscribed = false

    package init(token: String, giver: String?, isSubscribed: Bool = false) {
        self.token = token
        self.giver = giver
        self.isSubscribed = isSubscribed
    }
}

/// What became of the payment for a gift.
public enum MidgarGiftPayment: Sendable, Equatable {
    /// It went through, under the App Store's number for it.
    case paid(transactionID: String)
    /// Someone else has to approve it first.
    case waiting
    case cancelled
    case failed
}

/// Why something with a gift did not work.
public enum MidgarGiftProblem: Error, Sendable, Equatable, CaseIterable {
    /// They closed the App Store's sheet.
    case cancelled
    /// Someone else has to approve the payment. The gift shows up once they have.
    case waitsForApproval
    /// It is paid for, and the link is not here yet. It shows up by itself.
    case isOnItsWay
    /// Someone has opened it.
    case alreadyUsed
    /// The App Store gave the money back, or it never was a gift.
    case gone
    /// It is the one they bought.
    case own
    /// They opened it themselves, some time ago.
    case isTheirs
    /// It opens another app, or another kind of build.
    case otherApp
    /// They have it for good, so the gift stays whole for someone else.
    case alreadyHad
    case offline
    /// Anything else. Trying again later may help.
    case trouble

    /// Whether the gift itself is what stands in the way, so the invitation can be put away.
    var isFinal: Bool {
        [.alreadyUsed, .gone, .own, .isTheirs, .otherApp, .alreadyHad].contains(self)
    }
}
