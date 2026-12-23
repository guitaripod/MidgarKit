import Foundation

/// A word of the service's vocabulary. One this version does not know reads as ``unknown`` instead of failing the whole answer, so the service can learn new words without breaking the apps people already have.
public protocol MidgarBoardWord: RawRepresentable, Codable, Sendable, Hashable where RawValue == String {
    static var unknown: Self { get }
}

extension MidgarBoardWord {
    public init(from decoder: any Decoder) throws {
        self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Where a conversation stands.
public enum MidgarBoardStatus: String, MidgarBoardWord {
    case open
    /// Marcus is on it.
    case working
    /// A version has the fix; the conversation names it.
    case fixed
    /// Others reported the same thing, and it is on the list of known bugs.
    case known
    /// It cannot be found from what is written so far.
    case stuck
    case declined
    /// The person said it is gone.
    case solved
    case unknown
}

/// Who wrote a message.
public enum MidgarBoardAuthor: String, MidgarBoardWord {
    case person
    /// The AI that reads along for a person who said yes to it.
    case helper
    case marcus
    /// The board itself, saying what happened. Its messages carry a ``MidgarBoardEvent`` instead of words.
    case board
    case unknown
}

/// What the board says happened. The device puts it into the person's language.
public enum MidgarBoardEvent: String, MidgarBoardWord {
    case working, fixed, known, stuck, declined, solved, reopened
    /// The helper could not answer, so Marcus will.
    case helperAway = "helper_away"
    /// The helper answered enough for today, so Marcus will.
    case helperRest = "helper_rest"
    case unknown
}

/// What one side puts on a message of the other's. The service has one from each side for a message.
public enum MidgarBoardReaction: String, Codable, Sendable, Hashable, CaseIterable {
    case heart, up, laugh, party, wow, sad

    /// The character it is drawn as, the same everywhere.
    public var emoji: String {
        switch self {
        case .heart: "❤️"
        case .up: "👍"
        case .laugh: "😂"
        case .party: "🎉"
        case .wow: "😮"
        case .sad: "😢"
        }
    }
}

/// Whether the helper may read what this person writes.
public enum MidgarBoardHelper: String, MidgarBoardWord {
    /// Not here: a Kids app, a country without the model, or paused for everyone.
    case unavailable
    /// The person has not been asked.
    case unasked
    case on
    case off
    case unknown
}

/// A one-tap beginning for someone who does not know how to start.
public enum MidgarBoardStarter: String, MidgarBoardWord, CaseIterable {
    case crash, looks, slow, missing, idea
    case unknown

    public static var allCases: [MidgarBoardStarter] {
        [.crash, .looks, .slow, .missing, .idea]
    }
}

/// How the person came to the board.
public enum MidgarBoardDoor: String, MidgarBoardWord {
    case settings, screenshot, crash, shortcut, menu, answer
    case unknown
}

/// Where this copy of the app came from.
public enum MidgarBoardChannel: String, MidgarBoardWord {
    case appStore = "appstore"
    case testFlight = "testflight"
    case debug
    case unknown
}
