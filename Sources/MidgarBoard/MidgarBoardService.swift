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
    func thread(_ id: UUID, after seq: Int) async throws(MidgarHTTPError) -> MidgarBoardThread
    func delete(_ thread: UUID) async throws(MidgarHTTPError)
    func seen(_ thread: UUID, upTo seq: Int) async throws(MidgarHTTPError)
    func settle(_ thread: UUID, _ outcome: MidgarBoardOutcome, version: String?) async throws(MidgarHTTPError) -> MidgarBoardThread
    func facts(_ facts: MidgarBoardFacts, thread: UUID) async throws(MidgarHTTPError)
    func setHelper(_ on: Bool, thread: UUID?) async throws(MidgarHTTPError) -> MidgarBoardHelper
    func setMeToo(_ on: Bool, bug: Int, language: String?) async throws(MidgarHTTPError) -> [MidgarBoardKnownBug]
    func picture(_ id: UUID, thread: UUID) async throws(MidgarHTTPError) -> Data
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
            context: letter.isOpening ? letter.context : nil
        )
        let path = letter.isOpening ? "threads" : "\(Self.path(letter.thread))/messages"
        return try await client.send(MidgarRequest(service: Self.name, path: path, method: .post, body: body, idempotent: true))
    }

    func upload(_ data: Data, contentType: String, picture: UUID, thread: UUID) async throws(MidgarHTTPError) {
        _ = try await client.sendRaw(
            MidgarRequest(service: Self.name, path: "\(Self.path(thread))/pictures/\(Self.key(picture))", method: .put, rawBody: .init(data: data, contentType: contentType))
        )
    }

    func thread(_ id: UUID, after seq: Int) async throws(MidgarHTTPError) -> MidgarBoardThread {
        try await client.send(MidgarRequest(service: Self.name, path: Self.path(id), query: seq > 0 ? [URLQueryItem(name: "after", value: String(seq))] : []))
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
