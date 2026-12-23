import Foundation
@testable import MidgarBoard
@testable import MidgarBoardUI
@testable import MidgarCore
import MidgarUI

/// A board that answers at once from a few conversations written down here, for looking at the screens.
actor StageBoard: MidgarBoardServing {
    enum Scene {
        case fresh, busy, blocked
        /// One conversation that leads out of the app, with an address in it and an update in the store.
        case leading
        /// The same conversation in a children's app.
        case kids
        /// One conversation as long as they get.
        case long
        /// One conversation with everything a chat can hold: replies, reactions, bold words, a list, code, a message changed and one taken back, with two that are new.
        case lively
        /// More conversations than the first screen lists, the newest of them two pictures without a word.
        case many
    }

    static let now = Date(timeIntervalSince1970: 1_790_000_000)
    static let context = MidgarBoardContext(version: "2.4.0", build: "88", channel: .appStore, system: "iOS 27.2", device: "iPhone18,4", language: "en", textSize: "XL", assists: ["bold-text", "reduce-motion"], connection: "wifi", plan: "pro")
    static let bugs = [
        MidgarBoardKnownBug(id: 1, title: "The moon phase is a day off in the southern hemisphere", status: .working, people: 12, mine: true),
        MidgarBoardKnownBug(id: 2, title: "Compass spins after a call", people: 3, mine: false),
        MidgarBoardKnownBug(id: 3, title: "Sunset times are wrong while travelling", status: .fixed, fixedVersion: "2.5.0", people: 31, mine: true)
    ]
    static let open = UUID(uuidString: "00000000-0000-4000-8000-000000000001")!
    static let fixed = UUID(uuidString: "00000000-0000-4000-8000-000000000002")!
    static let asking = UUID(uuidString: "00000000-0000-4000-8000-000000000003")!
    static let coming = UUID(uuidString: "00000000-0000-4000-8000-000000000004")!
    static let longest = UUID(uuidString: "00000000-0000-4000-8000-000000000005")!
    static let wordless = UUID(uuidString: "00000000-0000-4000-8000-000000000006")!
    static let chatty = UUID(uuidString: "00000000-0000-4000-8000-000000000007")!
    static let shot = MidgarBoardPicture(id: UUID(uuidString: "00000000-0000-4000-8000-0000000000AA")!, width: 603, height: 1_311, stored: true)

    private var threads: [UUID: MidgarBoardThread] = [:]
    private var known: [MidgarBoardKnownBug]
    private var helper: MidgarBoardHelper
    private let isBlocked: Bool
    private(set) var letters: [MidgarBoardLetter] = []
    private(set) var outcomes: [MidgarBoardOutcome] = []
    private(set) var reactions: [MidgarBoardReaction?] = []
    private var refusal: MidgarHTTPError?

    init(_ scene: Scene) {
        isBlocked = scene == .blocked
        known = scene == .fresh || scene == .blocked ? [] : Self.bugs
        helper = scene == .busy ? .on : .unasked
        threads = switch scene {
        case .fresh, .blocked: [:]
        case .busy: Self.conversations()
        case .leading, .kids: Self.leading()
        case .long: Self.long()
        case .lively: Self.lively()
        case .many: Self.many()
        }
    }

    private static func ago(_ minutes: Double) -> Date {
        now.addingTimeInterval(-minutes * 60)
    }

    private static func thread(_ id: UUID, _ opening: String, _ status: MidgarBoardStatus, fixed: String? = nil, unread: Int = 0, minutes: Double, pictures: [MidgarBoardPicture] = [], _ rest: [MidgarBoardMessage]) -> (UUID, MidgarBoardThread) {
        let messages = [MidgarBoardMessage(seq: 1, id: id, author: .person, text: opening, pictures: pictures, at: ago(minutes))] + rest
        let last = messages[messages.count - 1]
        let summary = MidgarBoardSummary(id: id, status: status, fixedVersion: fixed, opening: opening, last: .init(author: last.author, event: last.event, text: last.text, at: last.at), unread: unread, createdAt: ago(minutes), updatedAt: last.at)
        return (id, MidgarBoardThread(summary: summary, context: context, messages: messages, helper: .on))
    }

    private static func leading() -> [UUID: MidgarBoardThread] {
        Dictionary(uniqueKeysWithValues: [
            thread(coming, "The flag of Wales is a mirror image.", .fixed, fixed: "2.5.0", minutes: 9_000, [
                MidgarBoardMessage(seq: 2, author: .marcus, text: "You are right. The one at https://midgarcorp.cc/flags is turned the right way.", at: ago(400)),
                MidgarBoardMessage(seq: 3, author: .board, event: .fixed, text: "2.5.0", at: ago(300))
            ])
        ])
    }

    private static func long() -> [UUID: MidgarBoardThread] {
        Dictionary(uniqueKeysWithValues: [
            thread(longest, "1", .open, minutes: 12_000, (2...200).map { number in
                MidgarBoardMessage(seq: number, id: UUID(), author: number.isMultiple(of: 2) ? .helper : .person, text: number.isMultiple(of: 3) ? "\(number). It happened again this morning, right after I opened the map and turned the phone." : "\(number)", at: ago(Double(200 - number) * 60))
            })
        ])
    }

    private static func lively() -> [UUID: MidgarBoardThread] {
        var (id, talk) = thread(chatty, "The map stays grey after I open it from the widget.", .open, unread: 2, minutes: 2_000, [
            MidgarBoardMessage(seq: 2, author: .marcus, text: "Thanks for telling me! Two things would help me:\n- which **widget** it is\n- whether `Low Power Mode` was on", at: ago(1_900), mine: .up, isEdited: true),
            MidgarBoardMessage(seq: 3, id: UUID(), author: .person, text: "The large one, and yes, it was on.", at: ago(1_800), replyTo: 2, his: .heart),
            MidgarBoardMessage(seq: 4, author: .marcus, at: ago(1_700), isWithdrawn: true),
            MidgarBoardMessage(seq: 5, author: .marcus, text: "That is it. The map waits for a picture that never comes while the phone saves power.", at: ago(30), replyTo: 3),
            MidgarBoardMessage(seq: 6, author: .marcus, text: "It is fixed in the next version. 🎉", at: ago(29))
        ])
        talk.marcusSeq = 3
        return [id: talk]
    }

    private static func many() -> [UUID: MidgarBoardThread] {
        let pictures = [shot, MidgarBoardPicture(id: longest, width: 1_311, height: 603, stored: true)]
        return Dictionary(uniqueKeysWithValues: [thread(wordless, "", .open, minutes: 5, pictures: pictures, [])] + (1...7).map { number in
            thread(UUID(), "Report \(number)", .open, minutes: Double(number) * 100, [])
        })
    }

    private static func conversations() -> [UUID: MidgarBoardThread] {
        Dictionary(uniqueKeysWithValues: [
            thread(open, "The clock on the widget is two minutes behind until I open the app.", .open, unread: 1, minutes: 3_000, pictures: [shot], [
                MidgarBoardMessage(seq: 2, author: .helper, text: "Thanks, that is clear. Does it also happen with the small widget, or only with the large one?", choices: ["Both", "Only the large one"], at: ago(2_999)),
                MidgarBoardMessage(seq: 3, id: UUID(), author: .person, text: "Only the large one", at: ago(2_900)),
                MidgarBoardMessage(seq: 4, author: .board, event: .working, at: ago(70)),
                MidgarBoardMessage(seq: 5, author: .marcus, text: "Found it: the large widget asked for the time once an hour. More about widgets is at https://midgarcorp.cc/solar-beam.", at: ago(12))
            ]),
            thread(fixed, "It crashed", .fixed, fixed: "2.4.0", minutes: 9_000, [
                MidgarBoardMessage(seq: 2, author: .helper, text: "I am sorry about that. What were you doing right before it closed?", at: ago(8_999)),
                MidgarBoardMessage(seq: 3, id: UUID(), author: .person, text: "Turning the phone while the map was loading", at: ago(8_990)),
                MidgarBoardMessage(seq: 4, author: .board, event: .fixed, text: "2.4.0", at: ago(300))
            ]),
            thread(asking, "Could the sunrise alarm use my own sounds?", .open, minutes: 40, [
                MidgarBoardMessage(seq: 2, author: .helper, text: "Good idea. Which sounds do you mean?", choices: ["Songs from my library", "Recordings of my own", "Both of them"], at: ago(39))
            ])
        ])
    }

    static func picture() -> Data {
        Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAACCAYAAACZgbYnAAAAEklEQVR4nGN4kaTzn+HXcd//ABpGBYMTEJueAAAAAElFTkSuQmCC") ?? Data()
    }

    /// From now on every conversation has all the messages it can hold, which is said after as long as a near server needs.
    func fillUp() {
        refusal = .server(status: 409, code: "conversation_full", message: "conversation_full")
    }

    /// From now on nothing that is written here is taken, which is said after as long as a near server needs.
    func turnAway() {
        refusal = .server(status: 422, code: "invalid_text", message: "invalid_text")
    }

    /// Somebody writes in a conversation, which the device hears of the next time it asks.
    func answer(_ text: String, by author: MidgarBoardAuthor = .marcus, choices: [String] = [], in thread: UUID) {
        let seq = (threads[thread]?.messages.last?.seq ?? 0) + 1
        threads[thread]?.messages.append(MidgarBoardMessage(seq: seq, author: author, text: text, choices: choices, at: Self.now))
        threads[thread]?.isWriting = false
    }

    /// The helper begins to read a conversation, which the device hears of the next time it asks.
    func think(in thread: UUID) {
        threads[thread]?.isWriting = true
    }

    // MARK: The service

    func home(language: String?) async throws(MidgarHTTPError) -> MidgarBoardHome {
        MidgarBoardHome(threads: threads.values.map(\.summary).sorted { $0.updatedAt > $1.updatedAt }, known: known, helper: helper, blocked: isBlocked)
    }

    func post(_ letter: MidgarBoardLetter) async throws(MidgarHTTPError) -> MidgarBoardThread {
        if let refusal {
            try? await Task.sleep(for: .milliseconds(40))
            throw refusal
        }
        letters.append(letter)
        var thread = threads[letter.thread] ?? MidgarBoardThread(summary: MidgarBoardSummary(id: letter.thread, opening: letter.text, createdAt: Self.now, updatedAt: Self.now), context: letter.context ?? MidgarBoardContext(), helper: helper)
        thread.messages.append(MidgarBoardMessage(seq: thread.messages.count + 1, id: letter.id, author: .person, text: letter.text, pictures: letter.pictures, at: Self.now))
        thread.helper = helper
        threads[letter.thread] = thread
        return thread
    }

    func upload(_ data: Data, contentType: String, picture: UUID, thread: UUID) async throws(MidgarHTTPError) {}

    func thread(_ id: UUID, since rev: Int) async throws(MidgarHTTPError) -> MidgarBoardThread {
        guard let thread = threads[id] else {
            throw .server(status: 410, code: "gone", message: "gone")
        }
        return thread
    }

    func listen(to thread: UUID, since rev: Int) async -> MidgarBoardLine? {
        nil
    }

    func react(_ reaction: MidgarBoardReaction?, to seq: Int, in thread: UUID) async throws(MidgarHTTPError) -> MidgarBoardThread {
        reactions.append(reaction)
        guard var found = threads[thread], let index = found.messages.firstIndex(where: { $0.seq == seq }) else {
            throw .server(status: 410, code: "gone", message: "gone")
        }
        found.messages[index].mine = reaction
        threads[thread] = found
        return found
    }

    func delete(_ thread: UUID) async throws(MidgarHTTPError) {
        threads[thread] = nil
    }

    func seen(_ thread: UUID, upTo seq: Int) async throws(MidgarHTTPError) {}

    func settle(_ thread: UUID, _ outcome: MidgarBoardOutcome, version: String?) async throws(MidgarHTTPError) -> MidgarBoardThread {
        outcomes.append(outcome)
        guard var found = threads[thread] else {
            throw .server(status: 410, code: "gone", message: "gone")
        }
        found.messages.append(MidgarBoardMessage(seq: found.messages.count + 1, author: .board, event: outcome == .gone ? .solved : .reopened, at: Self.now))
        found.summary.status = outcome == .gone ? .solved : .open
        threads[thread] = found
        return found
    }

    func facts(_ facts: MidgarBoardFacts, thread: UUID) async throws(MidgarHTTPError) {}

    func setHelper(_ on: Bool, thread: UUID?) async throws(MidgarHTTPError) -> MidgarBoardHelper {
        helper = on ? .on : .off
        return helper
    }

    func setMeToo(_ on: Bool, bug: Int, language: String?) async throws(MidgarHTTPError) -> [MidgarBoardKnownBug] {
        known = known.map { $0.id == bug ? $0.counting(on) : $0 }
        return known
    }

    func picture(_ id: UUID, thread: UUID) async throws(MidgarHTTPError) -> Data {
        Self.picture()
    }

    // MARK: A model on this board

    /// The folder every stage keeps its files in. It goes when the process ends.
    private static let files: URL = {
        atexit { try? FileManager.default.removeItem(at: StageBoard.place) }
        return place
    }()

    private static var place: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("board-stage-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
    }

    @MainActor
    static func model(_ scene: Scene, board: StageBoard? = nil) -> MidgarBoardModel {
        let folder = files.appendingPathComponent(UUID().uuidString, isDirectory: true)
        var surroundings = MidgarBoardSurroundings.live
        surroundings.now = { now }
        surroundings.listing = { MidgarAppStoreLookup.Listing(version: "2.5.0", page: URL(fileURLWithPath: "/dev/null")) }
        surroundings.version = "2.4.0"
        surroundings.read = { _ in nil }
        surroundings.translate = { _, _ in nil }
        return MidgarBoardModel(
            configuration: MidgarBoardConfiguration(client: MidgarHTTPClient(configuration: MidgarHTTPConfiguration(appID: "solar-beam", tokenProvider: nil)), audience: scene == .kids ? .grownUps : .everyone, wording: .bug, plan: { "pro" }),
            service: board ?? StageBoard(scene),
            store: MidgarBoardStore(appID: "solar-beam", directory: folder, caches: folder.appendingPathComponent("caches"), now: { now }),
            surroundings: surroundings
        )
    }
}
