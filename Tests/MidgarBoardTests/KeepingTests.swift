import Foundation
import Testing
@testable import MidgarBoard
@testable import MidgarCore

@Suite("The board's files")
struct StoreTests {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("board-store-\(UUID().uuidString)", isDirectory: true)
    private let clock = BoardClock()

    private func store(bytes: Int = 40 * 1_024 * 1_024) -> MidgarBoardStore {
        MidgarBoardStore(appID: "solar-beam", directory: directory, caches: directory.appendingPathComponent("caches"), limits: .init(age: 100, bytes: bytes, interval: .seconds(3_600)), now: { [clock] in clock.now })
    }

    private func finish() {
        try? FileManager.default.removeItem(at: directory)
    }

    @Test("write the newest record whatever order the saves arrive in")
    func order() async {
        defer { finish() }
        let store = store()
        var newer = MidgarBoardRecord()
        newer.deletions = [UUID()]
        await store.save(newer, number: 2)
        await store.save(MidgarBoardRecord(), number: 1)
        #expect(await store.open() == newer)
    }

    @Test("lose the pictures nothing refers to any more when the board opens, and keep the others")
    func orphans() async {
        defer { finish() }
        let store = store()
        let (kept, orphan) = (UUID(), UUID())
        #expect(await store.add(Data("kept".utf8), for: kept))
        #expect(await store.add(Data("orphan".utf8), for: orphan))
        var record = MidgarBoardRecord()
        record.drafts[""] = MidgarBoardDraft(pictures: [MidgarBoardPicture(id: kept, width: 1, height: 1)])
        await store.save(record, number: 1)
        _ = await store.open()
        #expect(await store.waitingData(kept) == Data("kept".utf8))
        #expect(await store.waitingData(orphan) == nil)
    }

    @Test("drop cached pictures by age and by size, the longest unseen first")
    func limits() async {
        defer { finish() }
        let store = store(bytes: 25)
        let ids = (0..<4).map { _ in UUID() }
        await store.keep(Data(count: 10), for: ids[0])
        _ = await store.data(ids[0])
        clock.pass(60)
        for id in ids[1...] {
            await store.keep(Data(count: 10), for: id)
            _ = await store.data(id)
            clock.pass(10)
        }
        _ = await store.data(ids[1])
        clock.pass(20)
        await store.clean()
        #expect(await store.data(ids[0]) == nil)
        #expect(await store.data(ids[1]) != nil)
        #expect(await store.data(ids[2]) == nil)
        #expect(await store.data(ids[3]) != nil)
    }

    @Test("are gone after erasing, and a late save does not bring them back")
    func erase() async {
        defer { finish() }
        let store = store()
        var record = MidgarBoardRecord()
        record.deletions = [UUID()]
        await store.save(record, number: 1)
        let picture = UUID()
        await store.keep(Data(count: 1), for: picture)
        await store.erase(number: 3)
        await store.save(record, number: 2)
        #expect(await store.open() == MidgarBoardRecord())
        #expect(await store.data(picture) == nil)
    }
}

@Suite("The board's record")
struct RecordTests {
    @Test("reads what it can of a record another version wrote")
    func lenient() throws {
        let id = UUID()
        let letter = MidgarBoardLetter(id: id, thread: id, text: "Hello", pictures: [], context: nil, writtenAt: Date(timeIntervalSince1970: 5))
        var record = MidgarBoardRecord()
        record.letters = [letter]
        record.drafts["x"] = MidgarBoardDraft(text: "Draft")
        var object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any])
        object["home"] = "something new"
        object["threads"] = [["unknown": true]]
        object["nudges"] = 7
        object["letters"] = [["id": 3], try #require((object["letters"] as? [Any])?.first)]
        let read = try JSONDecoder().decode(MidgarBoardRecord.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(read.letters == [letter])
        #expect(read.drafts == record.drafts)
        #expect(read.home == nil && read.threads.isEmpty && read.nudges == MidgarBoardNudges())
    }

    @Test("keeps the last conversations with their newest messages and nothing about this moment")
    func bounded() {
        let day = Date(timeIntervalSince1970: 1_790_000_000)
        var record = MidgarBoardRecord()
        record.threads = (0..<12).map { index in
            MidgarBoardThread(
                summary: MidgarBoardSummary(id: UUID(), opening: "\(index)", createdAt: day, updatedAt: day),
                messages: (1...80).map { MidgarBoardMessage(seq: $0, author: .marcus, text: "Hi", at: day) },
                isWriting: true,
                pollAfter: 2
            )
        }
        record.drafts = ["": MidgarBoardDraft(), "a": MidgarBoardDraft(text: "b")]
        record.announced = ["nowhere": day]
        let kept = record.bounded
        #expect(kept.threads.map(\.summary.opening) == (0..<8).map(String.init))
        #expect(kept.threads[0].messages.map(\.seq) == Array(21...80))
        #expect(!kept.threads[0].isWriting && kept.threads[0].pollAfter == 0)
        #expect(kept.drafts.count == 1 && kept.announced.isEmpty)
    }

    @Test("reads words the service learned later as unknown instead of failing")
    func newWords() throws {
        let json = #"{"id":"11111111-1111-4111-8111-111111111111","status":"parked","fixedVersion":null,"opening":"x","last":{"author":"robot","event":"moved","text":"","at":1790000000500},"unread":1,"createdAt":1790000000000,"updatedAt":1790000000500,"context":{},"messages":[{"seq":1,"id":null,"author":"robot","event":"moved","text":"","translation":null,"choices":[],"pictures":[],"at":1790000000000}],"helper":"asleep","writing":false,"pollAfter":0}"#
        let thread = try JSONDecoder().decode(MidgarBoardThread.self, from: Data(json.utf8))
        #expect(thread.summary.status == .unknown && thread.helper == .unknown)
        #expect(thread.summary.last?.author == .unknown && thread.messages.first?.event == .unknown)
        #expect(thread.summary.updatedAt == Date(timeIntervalSince1970: 1_790_000_000.5))
    }
}

@Suite("The device's connection")
struct ConnectionTests {
    @Test("tells whoever waits when it comes back, not when it only changes")
    func returns() async {
        let connection = MidgarBoardConnection()
        var returns = connection.returns().makeAsyncIterator()
        connection.note(isSatisfied: true, name: "wifi")
        connection.note(isSatisfied: true, name: "cellular")
        connection.note(isSatisfied: false, name: "offline")
        #expect(!connection.isOnline && connection.kind == "offline")
        connection.note(isSatisfied: true, name: "wifi")
        #expect(connection.isOnline && connection.kind == "wifi")
        #expect(await returns.next() != nil)
    }
}
