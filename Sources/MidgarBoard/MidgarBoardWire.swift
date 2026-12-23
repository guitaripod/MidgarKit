import Foundation

/// A moment the service writes as milliseconds since 1970.
@propertyWrapper
public struct MidgarBoardMilliseconds: Codable, Sendable, Hashable {
    public var wrappedValue: Date

    public init(wrappedValue: Date) {
        self.wrappedValue = wrappedValue
    }

    public init(from decoder: any Decoder) throws {
        wrappedValue = Date(timeIntervalSince1970: try decoder.singleValueContainer().decode(Double.self) / 1_000)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode((wrappedValue.timeIntervalSince1970 * 1_000).rounded())
    }
}

/// A picture of a message. Its bytes are asked for apart from the message.
public struct MidgarBoardPicture: Codable, Sendable, Hashable, Identifiable {
    public let id: UUID
    public let width: Int
    public let height: Int
    /// Whether the service has the bytes.
    public var stored: Bool

    public init(id: UUID, width: Int, height: Int, stored: Bool = false) {
        self.id = id
        self.width = width
        self.height = height
        self.stored = stored
    }
}

/// One message as the service holds it.
public struct MidgarBoardMessage: Codable, Sendable, Hashable {
    public let seq: Int
    /// The id the person's device gave it; nil for everyone else's.
    public let id: UUID?
    public let author: MidgarBoardAuthor
    public let event: MidgarBoardEvent?
    public let text: String
    /// The text in the person's language, when it was written in another.
    public let translation: String?
    /// Answers the helper suggests for its question.
    public let choices: [String]
    public internal(set) var pictures: [MidgarBoardPicture]
    @MidgarBoardMilliseconds public var at: Date
    /// The message it answers, by its ``seq``.
    public let replyTo: Int?
    /// What the person put on it.
    public internal(set) var mine: MidgarBoardReaction?
    /// What Marcus put on it.
    public let his: MidgarBoardReaction?
    /// Marcus changed his words since he sent them.
    public let isEdited: Bool
    /// Marcus took it back.
    public let isWithdrawn: Bool

    public init(
        seq: Int,
        id: UUID? = nil,
        author: MidgarBoardAuthor,
        event: MidgarBoardEvent? = nil,
        text: String = "",
        translation: String? = nil,
        choices: [String] = [],
        pictures: [MidgarBoardPicture] = [],
        at: Date,
        replyTo: Int? = nil,
        mine: MidgarBoardReaction? = nil,
        his: MidgarBoardReaction? = nil,
        isEdited: Bool = false,
        isWithdrawn: Bool = false
    ) {
        self.seq = seq
        self.id = id
        self.author = author
        self.event = event
        self.text = text
        self.translation = translation
        self.choices = choices
        self.pictures = pictures
        _at = MidgarBoardMilliseconds(wrappedValue: at)
        self.replyTo = replyTo
        self.mine = mine
        self.his = his
        self.isEdited = isEdited
        self.isWithdrawn = isWithdrawn
    }

    private enum CodingKeys: String, CodingKey {
        case seq, id, author, event, text, translation, choices, pictures, at, replyTo, mine, his
        case isEdited = "edited"
        case isWithdrawn = "withdrawn"
    }

    /// Reads a message, also one kept by a version that knew no replies and reactions. A reaction this version does not know is none.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        seq = try container.decode(Int.self, forKey: .seq)
        id = try container.decodeIfPresent(UUID.self, forKey: .id)
        author = try container.decode(MidgarBoardAuthor.self, forKey: .author)
        event = try container.decodeIfPresent(MidgarBoardEvent.self, forKey: .event)
        text = try container.decode(String.self, forKey: .text)
        translation = try container.decodeIfPresent(String.self, forKey: .translation)
        choices = try container.decode([String].self, forKey: .choices)
        pictures = try container.decode([MidgarBoardPicture].self, forKey: .pictures)
        _at = try container.decode(MidgarBoardMilliseconds.self, forKey: .at)
        replyTo = try container.decodeIfPresent(Int.self, forKey: .replyTo)
        mine = try? container.decodeIfPresent(MidgarBoardReaction.self, forKey: .mine)
        his = try? container.decodeIfPresent(MidgarBoardReaction.self, forKey: .his)
        isEdited = try container.decodeIfPresent(Bool.self, forKey: .isEdited) ?? false
        isWithdrawn = try container.decodeIfPresent(Bool.self, forKey: .isWithdrawn) ?? false
    }
}

/// A conversation as the list shows it.
public struct MidgarBoardSummary: Codable, Sendable, Hashable, Identifiable {
    public struct Last: Codable, Sendable, Hashable {
        public let author: MidgarBoardAuthor
        public let event: MidgarBoardEvent?
        public let text: String
        @MidgarBoardMilliseconds public var at: Date

        public init(author: MidgarBoardAuthor, event: MidgarBoardEvent? = nil, text: String = "", at: Date) {
            self.author = author
            self.event = event
            self.text = text
            _at = MidgarBoardMilliseconds(wrappedValue: at)
        }
    }

    /// The id the person's device gave the conversation, which is that of its first message.
    public let id: UUID
    public var status: MidgarBoardStatus
    public var fixedVersion: String?
    /// The first words the person wrote.
    public var opening: String
    public var last: Last?
    public var unread: Int
    @MidgarBoardMilliseconds public var createdAt: Date
    @MidgarBoardMilliseconds public var updatedAt: Date

    public init(
        id: UUID,
        status: MidgarBoardStatus = .open,
        fixedVersion: String? = nil,
        opening: String,
        last: Last? = nil,
        unread: Int = 0,
        createdAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.status = status
        self.fixedVersion = fixedVersion
        self.opening = opening
        self.last = last
        self.unread = unread
        _createdAt = MidgarBoardMilliseconds(wrappedValue: createdAt)
        _updatedAt = MidgarBoardMilliseconds(wrappedValue: updatedAt)
    }
}

/// A conversation with everything said in it, or with what came or changed since a certain moment.
public struct MidgarBoardThread: Codable, Sendable, Hashable, Identifiable {
    public var summary: MidgarBoardSummary
    /// What the device sent along with the first message.
    public var context: MidgarBoardContext
    public var messages: [MidgarBoardMessage]
    public var helper: MidgarBoardHelper
    /// Whether the helper is writing an answer right now.
    public var isWriting: Bool
    /// Seconds until asking again makes sense while the conversation is on screen; 0 when nothing more is expected.
    public var pollAfter: Double
    /// Grows on the service with every change of the conversation, so two answers can be told apart by age.
    public var rev: Int
    /// The newest message Marcus has seen.
    public var marcusSeq: Int
    /// Up to which ``rev`` this device has everything. Only a reading moves it: what comes back from sending something carries the newest messages and no older one that changed.
    var knownTo: Int

    public var id: UUID {
        summary.id
    }

    public init(
        summary: MidgarBoardSummary,
        context: MidgarBoardContext = MidgarBoardContext(),
        messages: [MidgarBoardMessage] = [],
        helper: MidgarBoardHelper = .unavailable,
        isWriting: Bool = false,
        pollAfter: Double = 0,
        rev: Int = 0,
        marcusSeq: Int = 0
    ) {
        self.summary = summary
        self.context = context
        self.messages = messages
        self.helper = helper
        self.isWriting = isWriting
        self.pollAfter = pollAfter
        self.rev = rev
        self.marcusSeq = marcusSeq
        knownTo = 0
    }

    private enum CodingKeys: String, CodingKey {
        case context, messages, helper, pollAfter, rev, marcusSeq, knownTo
        case isWriting = "writing"
    }

    public init(from decoder: any Decoder) throws {
        summary = try MidgarBoardSummary(from: decoder)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        context = try container.decodeIfPresent(MidgarBoardContext.self, forKey: .context) ?? MidgarBoardContext()
        messages = try container.decode([MidgarBoardMessage].self, forKey: .messages)
        helper = try container.decode(MidgarBoardHelper.self, forKey: .helper)
        isWriting = try container.decodeIfPresent(Bool.self, forKey: .isWriting) ?? false
        pollAfter = try container.decodeIfPresent(Double.self, forKey: .pollAfter) ?? 0
        rev = try container.decodeIfPresent(Int.self, forKey: .rev) ?? 0
        marcusSeq = try container.decodeIfPresent(Int.self, forKey: .marcusSeq) ?? 0
        knownTo = try container.decodeIfPresent(Int.self, forKey: .knownTo) ?? 0
    }

    public func encode(to encoder: any Encoder) throws {
        try summary.encode(to: encoder)
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(context, forKey: .context)
        try container.encode(messages, forKey: .messages)
        try container.encode(helper, forKey: .helper)
        try container.encode(isWriting, forKey: .isWriting)
        try container.encode(pollAfter, forKey: .pollAfter)
        try container.encode(rev, forKey: .rev)
        try container.encode(marcusSeq, forKey: .marcusSeq)
        try container.encode(knownTo, forKey: .knownTo)
    }
}

/// A bug on the public list, which a person can say they have too instead of writing.
public struct MidgarBoardKnownBug: Codable, Sendable, Hashable, Identifiable {
    public let id: Int
    public let title: String
    public let status: MidgarBoardStatus
    public let fixedVersion: String?
    public var people: Int
    /// Whether this person said they have it too.
    public var mine: Bool

    public init(id: Int, title: String, status: MidgarBoardStatus = .known, fixedVersion: String? = nil, people: Int, mine: Bool) {
        self.id = id
        self.title = title
        self.status = status
        self.fixedVersion = fixedVersion
        self.people = people
        self.mine = mine
    }
}

/// Everything the board's first screen shows.
public struct MidgarBoardHome: Codable, Sendable, Hashable {
    public var threads: [MidgarBoardSummary]
    public var known: [MidgarBoardKnownBug]
    public var helper: MidgarBoardHelper
    public var blocked: Bool

    public init(threads: [MidgarBoardSummary] = [], known: [MidgarBoardKnownBug] = [], helper: MidgarBoardHelper = .unavailable, blocked: Bool = false) {
        self.threads = threads
        self.known = known
        self.helper = helper
        self.blocked = blocked
    }
}
