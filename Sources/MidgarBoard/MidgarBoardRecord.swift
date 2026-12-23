import Foundation

/// Everything the board remembers on the device between launches: what waits to be sent, what the person deleted or began to write, and the last answers of the service, so the board opens with something on it at once.
///
/// Each part is read on its own. A part an older or newer version wrote differently is dropped without taking the others with it, and a letter that cannot be read costs only that letter.
struct MidgarBoardRecord: Codable, Sendable, Equatable {
    #if os(tvOS)
    /// Fewer than elsewhere, because an Apple TV keeps only small state safe from being emptied.
    static let maximumThreads = 3
    static let maximumMessages = 20
    #else
    /// Conversations kept with their messages, the last opened first.
    static let maximumThreads = 8
    /// Messages kept of each.
    static let maximumMessages = 60
    #endif

    /// The person's answer about the helper, until the service has it.
    struct Choice: Codable, Sendable, Equatable {
        var on: Bool
        /// The conversation the question was answered in.
        var thread: UUID?
    }

    var home: MidgarBoardHome?
    var refreshedAt: Date?
    var threads: [MidgarBoardThread] = []
    var letters: [MidgarBoardLetter] = []
    /// Conversations the person deleted that the service has not confirmed gone.
    var deletions: [UUID] = []
    var choice: Choice?
    /// What the person began to write, by conversation; the key of one not begun yet is empty.
    var drafts: [String: MidgarBoardDraft] = [:]
    /// The newest answer in each conversation that a banner told about.
    var announced: [String: Date] = [:]
    /// Up to when the person read each conversation, for an answer of the service that does not know it yet.
    var seen: [String: Date] = [:]
    var nudges = MidgarBoardNudges()

    init() {}

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        home = try? container.decodeIfPresent(MidgarBoardHome.self, forKey: .home)
        refreshedAt = try? container.decodeIfPresent(Date.self, forKey: .refreshedAt)
        threads = Self.readable(MidgarBoardThread.self, in: container, forKey: .threads)
        letters = Self.readable(MidgarBoardLetter.self, in: container, forKey: .letters)
        deletions = Self.readable(UUID.self, in: container, forKey: .deletions)
        choice = try? container.decodeIfPresent(Choice.self, forKey: .choice)
        drafts = (try? container.decodeIfPresent([String: MidgarBoardDraft].self, forKey: .drafts)) ?? [:]
        announced = (try? container.decodeIfPresent([String: Date].self, forKey: .announced)) ?? [:]
        seen = (try? container.decodeIfPresent([String: Date].self, forKey: .seen)) ?? [:]
        nudges = (try? container.decodeIfPresent(MidgarBoardNudges.self, forKey: .nudges)) ?? MidgarBoardNudges()
    }

    /// The pictures that only this device has, which must outlive any cleaning.
    var picturesInUse: Set<UUID> {
        Set(letters.flatMap(\.picturesToSend) + drafts.values.flatMap { $0.pictures.map(\.id) })
    }

    /// The record cut to what is worth writing: the conversations opened last, each with its newest messages (one that lost some is read whole again), and nothing about this very moment.
    var bounded: MidgarBoardRecord {
        var record = self
        record.threads = threads.prefix(Self.maximumThreads).map { thread in
            var kept = thread
            kept.messages = Array(thread.messages.suffix(Self.maximumMessages))
            (kept.isWriting, kept.pollAfter) = (false, 0)
            if kept.messages.count < thread.messages.count {
                kept.knownTo = 0
            }
            return kept
        }
        record.drafts = drafts.filter { !$0.value.isEmpty }
        let conversations = Set((home?.threads ?? []).map { Self.key($0.id) })
        record.announced = announced.filter { conversations.contains($0.key) }
        record.seen = seen.filter { conversations.contains($0.key) }
        return record
    }

    /// How a conversation is named in ``drafts``, ``announced`` and ``seen``.
    static func key(_ conversation: UUID?) -> String {
        conversation?.uuidString.lowercased() ?? ""
    }

    /// An element that decodes to nothing instead of failing its list.
    private struct Lenient<Element: Decodable>: Decodable {
        let element: Element?

        init(from decoder: any Decoder) throws {
            element = try? Element(from: decoder)
        }
    }

    private static func readable<Element: Decodable, Key: CodingKey>(_ type: Element.Type, in container: KeyedDecodingContainer<Key>, forKey key: Key) -> [Element] {
        ((try? container.decodeIfPresent([Lenient<Element>].self, forKey: key)) ?? []).compactMap(\.element)
    }
}
