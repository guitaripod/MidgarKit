import Foundation

/// What a person is writing, kept until it is sent, so that closing the board by accident costs nothing.
public struct MidgarBoardDraft: Codable, Sendable, Hashable {
    public var text: String
    public var pictures: [MidgarBoardPicture]
    public var starter: MidgarBoardStarter?
    /// The fingerprint of the crash it is about.
    public var crash: String?
    /// The message it answers, by its number.
    public var replyTo: Int?

    public init(text: String = "", pictures: [MidgarBoardPicture] = [], starter: MidgarBoardStarter? = nil, crash: String? = nil, replyTo: Int? = nil) {
        self.text = text
        self.pictures = pictures
        self.starter = starter
        self.crash = crash
        self.replyTo = replyTo
    }

    /// The words without the space around them.
    var words: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether there is something in it for the board to take: words or a picture, not just what it answers.
    var isSendable: Bool {
        !words.isEmpty || !pictures.isEmpty
    }

    /// Whether the person has said something, a chosen beginning included, whose own words then go in place of theirs.
    public var saysSomething: Bool {
        isSendable || starter != nil
    }

    /// Whether there is nothing worth keeping.
    public var isEmpty: Bool {
        words.isEmpty && pictures.isEmpty && starter == nil && replyTo == nil
    }
}

/// Why the board will not take a message. Only the person can do something about it, so it stays where they see it.
public enum MidgarBoardRefusal: String, Codable, Sendable, Hashable {
    /// The conversation was deleted, here or on another device.
    case gone
    /// The board is closed to this person.
    case blocked
    /// The board cannot take it as it is.
    case unacceptable
    /// This device cannot prove who is writing, so there would be no way to answer.
    case nameless
    /// The conversation holds no more messages.
    case full
}

/// A message on its way. It is written to disk before the first attempt and leaves only once the board has all of it, so neither a dead spot nor a closed app loses a word. Its id makes a repeated attempt harmless.
public struct MidgarBoardLetter: Codable, Sendable, Hashable, Identifiable {
    public let id: UUID
    /// The conversation it belongs to; its own id when it begins one.
    public let thread: UUID
    public let text: String
    public let pictures: [MidgarBoardPicture]
    /// The facts that go along, for a message that begins a conversation.
    public internal(set) var context: MidgarBoardContext?
    public let writtenAt: Date
    /// The message it answers, by its number.
    public let replyTo: Int?
    /// The board has the words; pictures may still be on their way.
    var isPosted = false
    /// The pictures the board has not confirmed.
    var picturesToSend: [UUID]
    public internal(set) var refusal: MidgarBoardRefusal?
    /// It was refused, and a later message of its conversation arrived.
    var isOvertaken = false
    /// No attempt before this moment, because the board said so.
    var notBefore: Date?

    init(id: UUID, thread: UUID, text: String, pictures: [MidgarBoardPicture], context: MidgarBoardContext?, writtenAt: Date, replyTo: Int? = nil) {
        self.id = id
        self.thread = thread
        self.text = text
        self.pictures = pictures
        self.context = context
        self.writtenAt = writtenAt
        self.replyTo = replyTo
        picturesToSend = pictures.map(\.id)
    }

    /// Whether this message begins its conversation.
    var isOpening: Bool {
        id == thread
    }

    var isDelivered: Bool {
        isPosted && picturesToSend.isEmpty
    }
}
