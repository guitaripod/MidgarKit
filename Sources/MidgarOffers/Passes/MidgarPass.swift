import Foundation

/// One month of the app for one friend, from the purchase it came with to the app its giver gets for it.
///
/// It never says who the friend is. ``label`` is what the giver wrote on it, and only their own phone knows that.
public struct MidgarPass: Sendable, Equatable, Codable, Identifiable {
    /// Where a pass is on its way round.
    public enum State: String, Sendable, Codable, CaseIterable {
        /// It waits for the friend to open it.
        case sent
        /// The friend's month runs.
        case used
        /// The month is over, and the friend may still buy.
        case over
        /// The friend bought the app, and the days a refund may take are not over yet.
        case bought
        /// The giver may pick an app for it.
        case ready
        /// The giver has picked.
        case picked
        /// Nobody opened it, or it was taken back.
        case returned
        /// It ended without a purchase.
        case closed
    }

    public let id: String
    /// The registry slug of the app it opens.
    public let app: String
    public var state: State
    public let sentAt: Date
    public let claimedAt: Date?
    /// When the friend's month ends.
    public let endsAt: Date?
    public let boughtAt: Date?
    /// When the giver may pick, once a friend has bought.
    public let readyAt: Date?
    /// The registry slug of the app that was picked for it.
    public let reward: String?
    /// The registry slugs the giver may pick from, once it is ``State/ready``.
    public let choice: [String]
    /// Who it is for, as the giver wrote it on this phone.
    public internal(set) var label: String?
    /// Where the friend taps. The service tells it once, so only the phone that made the pass has it, and only while the pass waits.
    public internal(set) var link: URL?

    package init(
        id: String, app: String, state: State, sentAt: Date, claimedAt: Date? = nil, endsAt: Date? = nil, boughtAt: Date? = nil,
        readyAt: Date? = nil, reward: String? = nil, choice: [String] = [], label: String? = nil, link: URL? = nil
    ) {
        self.id = id
        self.app = app
        self.state = state
        self.sentAt = sentAt
        self.claimedAt = claimedAt
        self.endsAt = endsAt
        self.boughtAt = boughtAt
        self.readyAt = readyAt
        self.reward = reward
        self.choice = choice
        self.label = label
        self.link = link
    }

    /// Whether the friend bought the app: a strand of light in the giver's ring.
    public var isKept: Bool {
        [.bought, .ready, .picked].contains(state)
    }
}

/// What this person has to pass on, and what came of what they passed on already.
public struct MidgarPassStanding: Sendable, Equatable, Codable {
    /// How long a friend has the app.
    public var days = 0
    /// How many passes came with the app.
    public var count = 0
    /// How many are still here to give.
    public var left = 0
    /// Whether they own what a pass opens. Only an owner has passes.
    public var owns = false
    /// Every pass they sent, the newest first.
    public var passes: [MidgarPass] = []
    /// When the month a friend lent this person ends, while it runs.
    public var borrowedUntil: Date?

    package init(days: Int = 0, count: Int = 0, left: Int = 0, owns: Bool = false, passes: [MidgarPass] = [], borrowedUntil: Date? = nil) {
        self.days = days
        self.count = count
        self.left = left
        self.owns = owns
        self.passes = passes
        self.borrowedUntil = borrowedUntil
    }

    /// Whether there is anything to show an owner: a pass to give, or one that is out.
    public var isWorthShowing: Bool {
        owns && (left > 0 || !passes.isEmpty)
    }

    /// The passes a friend bought through, whose giver may pick an app now.
    public var ready: [MidgarPass] {
        passes.filter { $0.state == .ready }
    }

    /// The friends who kept the app.
    public var kept: Int {
        passes.filter(\.isKept).count
    }
}

/// A pass somebody sent this person, waiting for their answer.
public struct MidgarPassInvitation: Sendable, Equatable, Codable {
    public let token: String
    /// The giver's name, as they wrote it into the link. It never reaches a server.
    public let giver: String?
    /// How long the app would be theirs, once the service has said.
    public internal(set) var days: Int?

    package init(token: String, giver: String?, days: Int? = nil) {
        self.token = token
        self.giver = giver
        self.days = days
    }
}

/// Why something with a pass did not work.
public enum MidgarPassProblem: Error, Sendable, Equatable, CaseIterable {
    /// Passes are switched off for this app right now.
    case notLending
    /// Only an owner has passes.
    case notYours
    case noneLeft
    /// Someone has opened it.
    case alreadyUsed
    /// It went back to its giver, or it never was a pass.
    case gone
    /// It is the person's own.
    case own
    /// It opens another app, or another kind of build.
    case otherApp
    /// The person has had the app's paid tier before, so the pass stays whole for someone new.
    case alreadyHad
    /// The app they picked is theirs already.
    case alreadyYours
    /// The phone could not show that it is one.
    case notADevice
    case offline
    /// Anything else. Trying again later may help.
    case trouble
}
