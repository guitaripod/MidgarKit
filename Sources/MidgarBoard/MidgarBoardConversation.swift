import Foundation
import MidgarCore

/// Whether this person already has the version that fixes what they reported.
public enum MidgarBoardFix: Sendable, Hashable {
    /// The version that runs has it. The version is nil when Marcus named none.
    case here(version: String?)
    /// The App Store offers a version that has it.
    case onTheStore(version: String, page: URL)
    /// It comes with a version the App Store does not offer yet.
    case coming(version: String)

    init(fixedVersion: String?, running: String?, listing: MidgarAppStoreLookup.Listing?) {
        guard let fixedVersion, MidgarCrashReplies.isVersion(fixedVersion) else {
            self = .here(version: nil)
            return
        }
        if let running, MidgarCrashReplies.isVersion(running), MidgarCrashReplies.compare(running, fixedVersion) != .orderedAscending {
            self = .here(version: fixedVersion)
        } else if let listing, MidgarCrashReplies.compare(listing.version, fixedVersion) != .orderedAscending {
            self = .onTheStore(version: fixedVersion, page: listing.page)
        } else {
            self = .coming(version: fixedVersion)
        }
    }
}

/// What keeps a message from going out right now. It goes by itself later.
public enum MidgarBoardTrouble: Sendable, Hashable {
    case offline
    /// The board cannot be reached or has its hands full.
    case unreachable
    /// The person wrote as much as the board takes in a day.
    case tomorrow
}

/// How far a message of the person's got.
public enum MidgarBoardDelivery: Sendable, Hashable {
    case sent
    case sending
    case waiting(MidgarBoardTrouble)
    case refused(MidgarBoardRefusal)
}

/// The message another one answers, in short.
public struct MidgarBoardQuote: Sendable, Hashable {
    /// Its number, to go there.
    public let seq: Int
    public let author: MidgarBoardAuthor
    /// Its first words; empty when it is only a picture.
    public let text: String
    public let hasPicture: Bool

    /// As much of a message as a quote ever shows.
    static let length = 200

    public init(seq: Int, author: MidgarBoardAuthor, text: String, hasPicture: Bool = false) {
        self.seq = seq
        self.author = author
        self.text = text
        self.hasPicture = hasPicture
    }

    init(_ message: MidgarBoardMessage, translation: String?) {
        self.init(seq: message.seq, author: message.author, text: String((translation ?? message.text).prefix(Self.length)), hasPicture: !message.pictures.isEmpty)
    }
}

/// Something a person, the helper or Marcus wrote.
public struct MidgarBoardBubble: Sendable, Hashable {
    public let author: MidgarBoardAuthor
    public let text: String
    public let translation: String?
    public let pictures: [MidgarBoardPicture]
    public let at: Date
    public let delivery: MidgarBoardDelivery
    /// Its number on the board, to react to it or answer it. Nil while it is on its way.
    public let seq: Int?
    /// What it answers.
    public let quote: MidgarBoardQuote?
    /// What the person put on it.
    public let mine: MidgarBoardReaction?
    /// What Marcus put on it.
    public let his: MidgarBoardReaction?
    /// Marcus changed it since.
    public let isEdited: Bool
    /// The newest of the person's messages Marcus has read, while he has not answered it.
    public let isRead: Bool

    public init(
        author: MidgarBoardAuthor,
        text: String,
        translation: String? = nil,
        pictures: [MidgarBoardPicture] = [],
        at: Date,
        delivery: MidgarBoardDelivery = .sent,
        seq: Int? = nil,
        quote: MidgarBoardQuote? = nil,
        mine: MidgarBoardReaction? = nil,
        his: MidgarBoardReaction? = nil,
        isEdited: Bool = false,
        isRead: Bool = false
    ) {
        self.author = author
        self.text = text
        self.translation = translation
        self.pictures = pictures
        self.at = at
        self.delivery = delivery
        self.seq = seq
        self.quote = quote
        self.mine = mine
        self.his = his
        self.isEdited = isEdited
        self.isRead = isRead
    }
}

/// Something the board says about a conversation.
public enum MidgarBoardNotice: Sendable, Hashable {
    /// The report arrived.
    case received
    case working
    case fixed(MidgarBoardFix)
    case known
    case stuck
    case declined
    case solved
    /// The person said it still happens, in this version.
    case reopened(version: String?)
    case helperAway
    case helperRest
}

/// One row of a conversation, top to bottom. What a row says and when it is there is decided here, once for every platform; the screens only draw it.
public struct MidgarBoardRow: Sendable, Hashable, Identifiable {
    /// Stays the same while a message travels from this device to the board, so its row does not blink.
    public enum ID: Hashable, Sendable {
        case written(UUID)
        case message(Int)
        case received
        case consent
        case writing
        case marcusWriting
        case unseen
        case choices
        case verdict
    }

    public enum Content: Sendable, Hashable {
        case bubble(MidgarBoardBubble)
        case notice(MidgarBoardNotice, at: Date)
        /// Asks whether the helper may read along.
        case consent
        /// The helper is writing.
        case writing
        /// Marcus is typing right now.
        case marcusWriting
        /// Everything below came since the person last looked.
        case unseen
        /// Answers to the helper's question, one tap each.
        case choices([String])
        /// Asks whether it is gone.
        case verdict
    }

    public let id: ID
    public let content: Content

    public init(id: ID, content: Content) {
        self.id = id
        self.content = content
    }
}

/// A conversation as a screen shows it: what the board has, what still waits on this device, and what the person can answer.
public struct MidgarBoardConversation: Sendable, Hashable, Identifiable {
    public let id: UUID
    public let status: MidgarBoardStatus
    public let rows: [MidgarBoardRow]
    /// What went along with the first message, once it is known.
    public let context: MidgarBoardContext?
    /// Whether everything said is here, rather than only what the list knew.
    public let isComplete: Bool

    /// A message in short, for the answer to it. Nil once it was taken back.
    public func quote(of seq: Int) -> MidgarBoardQuote? {
        for row in rows {
            if case .bubble(let bubble) = row.content, bubble.seq == seq {
                return MidgarBoardQuote(seq: seq, author: bubble.author, text: String((bubble.translation ?? bubble.text).prefix(MidgarBoardQuote.length)), hasPicture: !bubble.pictures.isEmpty)
            }
        }
        return nil
    }
}

/// Puts a conversation's rows together.
struct MidgarBoardComposition {
    let id: UUID
    let thread: MidgarBoardThread?
    /// Whether the board has the conversation, whether or not it was read yet.
    let isListed: Bool
    let letters: [MidgarBoardLetter]
    let helper: MidgarBoardHelper
    /// Whether the person just let the helper read this conversation.
    let awaitsHelper: Bool
    /// What this device translated, by message. An empty one says that there is nothing to translate.
    let translations: [Int: String]
    /// The first message the person had not seen when they opened the conversation.
    var firstUnseen: Int?
    var isMarcusTyping = false
    /// The message on the wire right now.
    let sending: UUID?
    /// What holds the others up.
    let trouble: MidgarBoardTrouble?
    let running: String?
    let listing: MidgarAppStoreLookup.Listing?

    var conversation: MidgarBoardConversation {
        MidgarBoardConversation(
            id: id,
            status: thread?.summary.status ?? .open,
            rows: rows,
            context: thread?.context ?? letters.first { $0.isOpening }?.context,
            isComplete: thread != nil || !isListed
        )
    }

    private var rows: [MidgarBoardRow] {
        let readSeq = readSeq
        var rows = messages.flatMap { row(for: $0, isRead: $0.seq == readSeq) }
        if let first = rows.firstIndex(where: { $0.id == .written(id) }), thread != nil {
            rows.insert(MidgarBoardRow(id: .received, content: .notice(.received, at: messages.first?.at ?? Date())), at: first + 1)
        }
        rows += waiting.map(row(for:))
        rows += questions
        if isMarcusTyping {
            rows.append(MidgarBoardRow(id: .marcusWriting, content: .marcusWriting))
        }
        return rows
    }

    /// Everything said that still stands. What Marcus took back leaves no trace.
    private var messages: [MidgarBoardMessage] {
        thread?.messages.filter { !$0.isWithdrawn } ?? []
    }

    /// The person's message that says Marcus read it: the newest one he has seen, as long as he has not written after it.
    private var readSeq: Int? {
        guard let thread, thread.marcusSeq > 0, let last = messages.last(where: { $0.author == .person && $0.seq <= thread.marcusSeq }) else {
            return nil
        }
        return messages.contains { $0.author == .marcus && $0.seq > last.seq } ? nil : last.seq
    }

    private func translation(of message: MidgarBoardMessage) -> String? {
        message.translation ?? translations[message.seq].flatMap { $0.isEmpty ? nil : $0 }
    }

    private func quote(_ seq: Int?) -> MidgarBoardQuote? {
        guard let seq, let message = messages.first(where: { $0.seq == seq }), message.author != .board else {
            return nil
        }
        return MidgarBoardQuote(message, translation: translation(of: message))
    }

    /// The letters the board has not taken yet. One whose pictures still travel is already among the messages.
    private var waiting: [MidgarBoardLetter] {
        let arrived = Set(messages.compactMap(\.id))
        return letters.filter { !arrived.contains($0.id) }
    }

    private var lastWords: MidgarBoardMessage? {
        messages.last { $0.author != .board }
    }

    /// What the person can answer with one tap, at most one of them at a time, and only while nothing of theirs is on its way. A message the board would not take as it was goes nowhere, so it is no reason to wait.
    private var questions: [MidgarBoardRow] {
        guard let thread, waiting.allSatisfy({ $0.refusal == .unacceptable || $0.refusal == .full }) else {
            return []
        }
        if thread.isWriting || awaitsHelper {
            return [MidgarBoardRow(id: .writing, content: .writing)]
        }
        if helper == .unasked, lastWords?.author == .person, thread.summary.status == .open {
            return [MidgarBoardRow(id: .consent, content: .consent)]
        }
        if thread.summary.status == .fixed, case .here = fix(thread.summary.fixedVersion) {
            return [MidgarBoardRow(id: .verdict, content: .verdict)]
        }
        if let last = messages.last, last.author == .helper, !last.choices.isEmpty {
            return [MidgarBoardRow(id: .choices, content: .choices(last.choices))]
        }
        return []
    }

    private func row(for message: MidgarBoardMessage, isRead: Bool) -> [MidgarBoardRow] {
        let divider = message.seq == firstUnseen && message.seq != messages.first?.seq ? [MidgarBoardRow(id: .unseen, content: .unseen)] : []
        return divider + drawn(message, isRead: isRead)
    }

    private func drawn(_ message: MidgarBoardMessage, isRead: Bool) -> [MidgarBoardRow] {
        let id = message.id.map(MidgarBoardRow.ID.written) ?? .message(message.seq)
        switch message.author {
        case .person, .helper, .marcus:
            let bubble = MidgarBoardBubble(
                author: message.author,
                text: message.text,
                translation: translation(of: message),
                pictures: message.pictures,
                at: message.at,
                delivery: letters.first { $0.id == message.id }.map(delivery(of:)) ?? .sent,
                seq: message.seq,
                quote: quote(message.replyTo),
                mine: message.mine,
                his: message.his,
                isEdited: message.isEdited,
                isRead: isRead
            )
            return [MidgarBoardRow(id: id, content: .bubble(bubble))]
        case .board:
            return notice(for: message).map { [MidgarBoardRow(id: id, content: .notice($0, at: message.at))] } ?? []
        case .unknown:
            return []
        }
    }

    private func row(for letter: MidgarBoardLetter) -> MidgarBoardRow {
        let bubble = MidgarBoardBubble(author: .person, text: letter.text, pictures: letter.pictures, at: letter.writtenAt, delivery: delivery(of: letter), quote: quote(letter.replyTo))
        return MidgarBoardRow(id: .written(letter.id), content: .bubble(bubble))
    }

    private func delivery(of letter: MidgarBoardLetter) -> MidgarBoardDelivery {
        if let refusal = letter.refusal {
            return .refused(refusal)
        }
        if letter.id == sending {
            return .sending
        }
        if letter.notBefore != nil {
            return letter.isPosted ? .sending : .waiting(.tomorrow)
        }
        return trouble.map(MidgarBoardDelivery.waiting) ?? .sending
    }

    private func notice(for message: MidgarBoardMessage) -> MidgarBoardNotice? {
        switch message.event {
        case .working: return .working
        case .fixed: return .fixed(fix(message.text.isEmpty ? thread?.summary.fixedVersion : message.text))
        case .known: return .known
        case .stuck: return .stuck
        case .declined: return .declined
        case .solved: return .solved
        case .reopened: return .reopened(version: message.text.isEmpty ? nil : message.text)
        case .helperAway: return .helperAway
        case .helperRest: return .helperRest
        case .unknown, nil: return nil
        }
    }

    private func fix(_ version: String?) -> MidgarBoardFix {
        MidgarBoardFix(fixedVersion: version, running: running, listing: listing)
    }
}
