import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import MidgarBoard
@testable import MidgarCore

/// Answers every request to one host with the same reply and remembers what was asked.
final class BoardStub: URLProtocol {
    struct Asked: Sendable {
        let line: String
        let type: String?
        let body: Data
    }

    private static let lock = NSLock()
    /// Written and read behind the lock only, because URLSession calls from its own threads.
    nonisolated(unsafe) private static var replies: [String: (Int, String)] = [:]
    /// Behind the lock as well.
    nonisolated(unsafe) private static var asked: [String: [Asked]] = [:]

    static func answer(_ host: String, _ status: Int, _ body: String) {
        lock.withLock { replies[host] = (status, body) }
    }

    static func requests(to host: String) -> [Asked] {
        lock.withLock { asked[host] ?? [] }
    }

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url, let host = url.host else {
            return
        }
        let line = "\(request.httpMethod ?? "") \(url.path)\(url.query.map { "?\($0)" } ?? "")"
        let asked = Asked(line: line, type: request.value(forHTTPHeaderField: "Content-Type"), body: Self.body(of: request))
        let (status, body) = Self.lock.withLock { () -> (Int, String) in
            Self.asked[host, default: []].append(asked)
            return Self.replies[host] ?? (599, "")
        }
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func body(of request: URLRequest) -> Data {
        guard let stream = request.httpBodyStream else {
            return request.httpBody ?? Data()
        }
        stream.open()
        defer { stream.close() }
        var (data, buffer) = (Data(), [UInt8](repeating: 0, count: 4_096))
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            data.append(buffer, count: count)
        }
        return data
    }
}

@Suite("The board's requests")
struct ServiceTests {
    private let host = "\(UUID().uuidString.lowercased()).test"
    private let thread = UUID(uuidString: "0A000000-0000-4000-8000-00000000000B") ?? UUID()
    private let answer = #"{"id":"0a000000-0000-4000-8000-00000000000b","status":"open","fixedVersion":null,"opening":"x","last":null,"unread":0,"createdAt":1,"updatedAt":1,"context":{"version":"2.4.0"},"messages":[],"helper":"on","writing":true,"pollAfter":2}"#
    private var path: String { "/v1/board/threads/0a000000-0000-4000-8000-00000000000b" }

    private var service: MidgarBoardService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [BoardStub.self]
        let base = URL(string: "https://\(host)") ?? URL(fileURLWithPath: "/")
        return MidgarBoardService(client: MidgarHTTPClient(configuration: MidgarHTTPConfiguration(baseURL: base, appID: "solar-beam", session: URLSession(configuration: configuration))))
    }

    private func body(_ request: BoardStub.Asked) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: request.body) as? [String: Any])
    }

    @Test("begin a conversation with its facts and add to one without them")
    func posting() async throws {
        BoardStub.answer(host, 200, answer)
        let picture = MidgarBoardPicture(id: thread, width: 3, height: 4)
        let context = MidgarBoardContext(version: "2.4.0", starter: .crash, from: .screenshot)
        let first = MidgarBoardLetter(id: thread, thread: thread, text: "Hello", pictures: [picture], context: context, writtenAt: Date())
        let read = try await service.post(first)
        #expect(read.id == thread && read.isWriting && read.pollAfter == 2 && read.helper == .on && read.context.version == "2.4.0")
        _ = try await service.post(MidgarBoardLetter(id: UUID(), thread: thread, text: "More", pictures: [], context: context, writtenAt: Date()))
        let asked = BoardStub.requests(to: host)
        #expect(asked.map(\.line) == ["POST /v1/board/threads", "POST \(path)/messages"])
        let opening = try body(asked[0])
        #expect(opening["id"] as? String == "0a000000-0000-4000-8000-00000000000b")
        #expect(opening["context"] as? [String: String] == ["version": "2.4.0", "starter": "crash", "from": "screenshot"])
        #expect((opening["pictures"] as? [[String: Any]])?.first?["width"] as? Int == 3)
        #expect(try body(asked[1])["context"] == nil)
    }

    @Test("send a picture byte for byte under its own type")
    func uploading() async throws {
        BoardStub.answer(host, 204, "")
        try await service.upload(Data([0xff, 0xd8, 0xff]), contentType: "image/jpeg", picture: thread, thread: thread)
        let asked = try #require(BoardStub.requests(to: host).first)
        #expect(asked.line == "PUT \(path)/pictures/0a000000-0000-4000-8000-00000000000b")
        #expect(asked.type == "image/jpeg" && asked.body == Data([0xff, 0xd8, 0xff]))
    }

    @Test("ask for what the service knows under the paths it knows")
    func paths() async throws {
        BoardStub.answer(host, 200, answer)
        _ = try await service.thread(thread, since: 0)
        _ = try await service.thread(thread, since: 7)
        _ = try await service.settle(thread, .still, version: "2.4.0")
        _ = try await service.react(.heart, to: 3, in: thread)
        _ = try await service.react(nil, to: 3, in: thread)
        BoardStub.answer(host, 204, "")
        try await service.seen(thread, upTo: 4)
        try await service.facts(MidgarBoardFacts(title: "T", summary: "S", kind: "report", language: nil), thread: thread)
        try await service.delete(thread)
        BoardStub.answer(host, 200, #"{"helper":"on"}"#)
        #expect(try await service.setHelper(true, thread: thread) == .on)
        BoardStub.answer(host, 200, #"{"known":[{"id":7,"title":"T","status":"known","fixedVersion":null,"people":2,"mine":true}]}"#)
        #expect(try await service.setMeToo(true, bug: 7, language: "fi").first?.mine == true)
        _ = try await service.setMeToo(false, bug: 7, language: nil)
        BoardStub.answer(host, 200, #"{"threads":[],"known":[],"helper":"unasked","blocked":false}"#)
        #expect(try await service.home(language: "pt-BR").helper == .unasked)
        let asked = BoardStub.requests(to: host)
        #expect(asked.map(\.line) == [
            "GET \(path)", "GET \(path)?rev=7", "POST \(path)/outcome", "POST \(path)/reaction", "POST \(path)/reaction", "POST \(path)/seen", "PUT \(path)/facts", "DELETE \(path)",
            "PUT /v1/board/helper", "PUT /v1/board/known/7/me-too?language=fi", "DELETE /v1/board/known/7/me-too", "GET /v1/board/home?language=pt-BR"
        ])
        #expect(try body(asked[2]) as? [String: String] == ["outcome": "still", "version": "2.4.0"])
        #expect(try body(asked[3])["reaction"] as? String == "heart" && body(asked[4])["reaction"] is NSNull)
        #expect(try body(asked[8])["thread"] as? String == "0a000000-0000-4000-8000-00000000000b")
    }
}
