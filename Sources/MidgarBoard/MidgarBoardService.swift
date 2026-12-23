import Foundation
import MidgarCore

/// What the person's device made of a report, for one no model on a server may read.
struct MidgarBoardFacts: Codable, Sendable, Equatable {
    var title: String
    var summary: String
    /// `report`, `idea`, `question`, `purchase` or `chat`.
    var kind: String
    var language: String?
}

/// Whether a fix holds for this person.
public enum MidgarBoardOutcome: String, Codable, Sendable {
    case gone, still
}

/// The calls the board makes, apart from the network so that tests can answer them.
protocol MidgarBoardServing: Sendable {
    func home(language: String?) async throws(MidgarHTTPError) -> MidgarBoardHome
    /// Sends the words of a letter: a new conversation when the letter begins one, otherwise a message in its conversation.
    func post(_ letter: MidgarBoardLetter) async throws(MidgarHTTPError) -> MidgarBoardThread
    func upload(_ data: Data, contentType: String, picture: UUID, thread: UUID) async throws(MidgarHTTPError)
    /// A conversation with the messages that came or changed since a ``MidgarBoardThread/rev``, or with all of them since 0.
    func thread(_ id: UUID, since rev: Int) async throws(MidgarHTTPError) -> MidgarBoardThread
    /// Listens to a conversation as it changes, from a ``MidgarBoardThread/rev`` on. Nil where nobody can.
    func listen(to thread: UUID, since rev: Int) async -> MidgarBoardLine?
    func react(_ reaction: MidgarBoardReaction?, to seq: Int, in thread: UUID) async throws(MidgarHTTPError) -> MidgarBoardThread
    func delete(_ thread: UUID) async throws(MidgarHTTPError)
    func seen(_ thread: UUID, upTo seq: Int) async throws(MidgarHTTPError)
    func settle(_ thread: UUID, _ outcome: MidgarBoardOutcome, version: String?) async throws(MidgarHTTPError) -> MidgarBoardThread
    func facts(_ facts: MidgarBoardFacts, thread: UUID) async throws(MidgarHTTPError)
    func setHelper(_ on: Bool, thread: UUID?) async throws(MidgarHTTPError) -> MidgarBoardHelper
    func setMeToo(_ on: Bool, bug: Int, language: String?) async throws(MidgarHTTPError) -> [MidgarBoardKnownBug]
    func picture(_ id: UUID, thread: UUID) async throws(MidgarHTTPError) -> Data
}

/// What an open conversation hears.
enum MidgarBoardSignal: Sendable {
    /// What came or changed since the last one.
    case thread(MidgarBoardThread)
    /// Marcus is typing right now.
    case typing
    /// The conversation was deleted.
    case gone
}

/// An open line to a conversation.
struct MidgarBoardLine: Sendable {
    /// Everything the board says, until the line breaks.
    let signals: AsyncStream<MidgarBoardSignal>
    /// Tells Marcus that the person is typing.
    let type: @Sendable () -> Void
}

/// The board service behind the gateway, at `/v1/board`.
struct MidgarBoardService: MidgarBoardServing {
    static let name = "board"

    let client: MidgarHTTPClient

    private struct Opening: Encodable, Sendable {
        let id: String
        let text: String
        let pictures: [PictureNote]
        let context: MidgarBoardContext?
        let replyTo: Int?
    }

    private struct Reacting: Encodable, Sendable {
        let seq: Int
        let reaction: MidgarBoardReaction?

        private enum CodingKeys: String, CodingKey {
            case seq, reaction
        }

        /// Writes a reaction that is taken off as null, which is not the same as leaving it out.
        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(seq, forKey: .seq)
            try container.encode(reaction, forKey: .reaction)
        }
    }

    /// One message of the socket: exactly one of these.
    private struct News: Decodable, Sendable {
        let thread: MidgarBoardThread?
        let typing: Bool?
        let gone: Bool?

        var signal: MidgarBoardSignal? {
            thread.map(MidgarBoardSignal.thread) ?? (typing == true ? .typing : gone == true ? .gone : nil)
        }
    }

    private struct PictureNote: Encodable, Sendable {
        let id: String
        let width: Int
        let height: Int
    }

    private struct Seen: Encodable, Sendable {
        let seq: Int
    }

    private struct Settling: Encodable, Sendable {
        let outcome: MidgarBoardOutcome
        let version: String?
    }

    private struct Consent: Codable, Sendable {
        let on: Bool
        let thread: String?
    }

    private struct HelperAnswer: Decodable, Sendable {
        let helper: MidgarBoardHelper
    }

    private struct KnownAnswer: Decodable, Sendable {
        let known: [MidgarBoardKnownBug]
    }

    func home(language: String?) async throws(MidgarHTTPError) -> MidgarBoardHome {
        try await client.send(MidgarRequest(service: Self.name, path: "home", query: Self.query(language)))
    }

    func post(_ letter: MidgarBoardLetter) async throws(MidgarHTTPError) -> MidgarBoardThread {
        let body = Opening(
            id: Self.key(letter.id),
            text: letter.text,
            pictures: letter.pictures.map { PictureNote(id: Self.key($0.id), width: $0.width, height: $0.height) },
            context: letter.isOpening ? letter.context : nil,
            replyTo: letter.replyTo
        )
        let path = letter.isOpening ? "threads" : "\(Self.path(letter.thread))/messages"
        return try await client.send(MidgarRequest(service: Self.name, path: path, method: .post, body: body, idempotent: true))
    }

    func upload(_ data: Data, contentType: String, picture: UUID, thread: UUID) async throws(MidgarHTTPError) {
        _ = try await client.sendRaw(
            MidgarRequest(service: Self.name, path: "\(Self.path(thread))/pictures/\(Self.key(picture))", method: .put, rawBody: .init(data: data, contentType: contentType))
        )
    }

    func thread(_ id: UUID, since rev: Int) async throws(MidgarHTTPError) -> MidgarBoardThread {
        try await client.send(MidgarRequest(service: Self.name, path: Self.path(id), query: Self.query(since: rev)))
    }

    func listen(to thread: UUID, since rev: Int) async -> MidgarBoardLine? {
        guard let socket = try? await client.socket(MidgarRequest(service: Self.name, path: "\(Self.path(thread))/live", query: Self.query(since: rev))) else {
            return nil
        }
        let texts = socket.texts()
        let signals = AsyncStream<MidgarBoardSignal> { continuation in
            let reading = Task {
                for await text in texts {
                    if let signal = (try? JSONDecoder().decode(News.self, from: Data(text.utf8)))?.signal {
                        continuation.yield(signal)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                reading.cancel()
                socket.close()
            }
        }
        return MidgarBoardLine(signals: signals) { socket.say(#"{"typing":true}"#) }
    }

    func react(_ reaction: MidgarBoardReaction?, to seq: Int, in thread: UUID) async throws(MidgarHTTPError) -> MidgarBoardThread {
        try await client.send(
            MidgarRequest(service: Self.name, path: "\(Self.path(thread))/reaction", method: .post, body: Reacting(seq: seq, reaction: reaction), idempotent: true)
        )
    }

    private static func query(since rev: Int) -> [URLQueryItem] {
        rev > 0 ? [URLQueryItem(name: "rev", value: String(rev))] : []
    }

    func delete(_ thread: UUID) async throws(MidgarHTTPError) {
        _ = try await client.sendRaw(MidgarRequest(service: Self.name, path: Self.path(thread), method: .delete))
    }

    func seen(_ thread: UUID, upTo seq: Int) async throws(MidgarHTTPError) {
        _ = try await client.sendRaw(MidgarRequest(service: Self.name, path: "\(Self.path(thread))/seen", method: .post, body: Seen(seq: seq), idempotent: true))
    }

    func settle(_ thread: UUID, _ outcome: MidgarBoardOutcome, version: String?) async throws(MidgarHTTPError) -> MidgarBoardThread {
        try await client.send(
            MidgarRequest(service: Self.name, path: "\(Self.path(thread))/outcome", method: .post, body: Settling(outcome: outcome, version: version), idempotent: true)
        )
    }

    func facts(_ facts: MidgarBoardFacts, thread: UUID) async throws(MidgarHTTPError) {
        _ = try await client.sendRaw(MidgarRequest(service: Self.name, path: "\(Self.path(thread))/facts", method: .put, body: facts))
    }

    func setHelper(_ on: Bool, thread: UUID?) async throws(MidgarHTTPError) -> MidgarBoardHelper {
        let answer: HelperAnswer = try await client.send(
            MidgarRequest(service: Self.name, path: "helper", method: .put, body: Consent(on: on, thread: thread.map(Self.key)))
        )
        return answer.helper
    }

    func setMeToo(_ on: Bool, bug: Int, language: String?) async throws(MidgarHTTPError) -> [MidgarBoardKnownBug] {
        let answer: KnownAnswer = try await client.send(
            MidgarRequest(service: Self.name, path: "known/\(bug)/me-too", method: on ? .put : .delete, query: Self.query(language))
        )
        return answer.known
    }

    func picture(_ id: UUID, thread: UUID) async throws(MidgarHTTPError) -> Data {
        try await client.sendRaw(MidgarRequest(service: Self.name, path: "\(Self.path(thread))/pictures/\(Self.key(id))")).0
    }

    private static func key(_ id: UUID) -> String {
        id.uuidString.lowercased()
    }

    private static func path(_ thread: UUID) -> String {
        "threads/\(key(thread))"
    }

    private static func query(_ language: String?) -> [URLQueryItem] {
        language.map { [URLQueryItem(name: "language", value: $0)] } ?? []
    }
}
