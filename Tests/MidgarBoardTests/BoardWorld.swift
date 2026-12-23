import Foundation
import Testing
@testable import MidgarBoard
@testable import MidgarCore

/// A clock that stands still until a test moves it, and wakes whoever sleeps on it in time.
///
/// Unchecked because sleepers come from every task; the lock guards all of it.
final class BoardClock: @unchecked Sendable {
    private struct Sleeper {
        let id: UUID
        let until: Date
        let wake: CheckedContinuation<Void, any Error>
    }

    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 1_790_000_000)
    private var sleepers: [Sleeper] = []
    private var asked: [Duration] = []

    var now: Date {
        lock.withLock { current }
    }

    /// Every pause anyone asked for, in order.
    var pauses: [Duration] {
        lock.withLock { asked }
    }

    var sleeping: Int {
        lock.withLock { sleepers.count }
    }

    func sleep(_ duration: Duration) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (wake: CheckedContinuation<Void, any Error>) in
                let isCancelled = lock.withLock { () -> Bool in
                    asked.append(duration)
                    guard !Task.isCancelled else {
                        return true
                    }
                    let seconds = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
                    sleepers.append(Sleeper(id: id, until: current.addingTimeInterval(seconds), wake: wake))
                    return false
                }
                if isCancelled {
                    wake.resume(throwing: CancellationError())
                }
            }
        } onCancel: {
            let sleeper = lock.withLock { () -> Sleeper? in
                sleepers.firstIndex { $0.id == id }.map { sleepers.remove(at: $0) }
            }
            sleeper?.wake.resume(throwing: CancellationError())
        }
    }

    func pass(_ seconds: TimeInterval) {
        let due = lock.withLock { () -> [Sleeper] in
            current.addTimeInterval(seconds)
            let due = sleepers.filter { $0.until <= current }
            sleepers.removeAll { $0.until <= current }
            return due
        }
        for sleeper in due.sorted(by: { $0.until < $1.until }) {
            sleeper.wake.resume()
        }
    }
}

/// A board that lives in memory and behaves like the service: it knows a message by its id, forgets nothing it was told, and answers in the service's shapes. A test can make it fail, or hold an answer back.
actor PretendBoard: MidgarBoardServing {
    struct Conversation {
        var summary: MidgarBoardSummary
        var context: MidgarBoardContext
        var messages: [MidgarBoardMessage] = []
        var isWriting = false
        var pollAfter = 0.0
        var rev = 0
        var marcusSeq = 0
        /// The moment each message last changed. One a test put there itself changed when it was written.
        var changed: [Int: Int] = [:]

        mutating func touch(_ seq: Int? = nil) {
            rev = max(rev, messages.count) + 1
            if let seq {
                changed[seq] = rev
            }
        }

        func messages(since known: Int) -> [MidgarBoardMessage] {
            messages.filter { (changed[$0.seq] ?? $0.seq) > known }
        }
    }

    /// What was asked, in order, as short words such as `post`, `upload`, `thread 0`.
    private(set) var asked: [String] = []
    private(set) var letters: [MidgarBoardLetter] = []
    private(set) var pictures: [UUID: Data] = [:]
    private(set) var facts: [UUID: MidgarBoardFacts] = [:]
    private(set) var seen: [UUID: Int] = [:]
    private(set) var languages: [String?] = []
    private(set) var outcomes: [String] = []
    private var conversations: [UUID: Conversation] = [:]
    private var known: [MidgarBoardKnownBug] = []
    private var helper: MidgarBoardHelper = .unasked
    private var isBlocked = false
    private var failures: [String: [MidgarHTTPError]] = [:]
    private var lost: [String: Int] = [:]
    private var gates: [String: [CheckedContinuation<Void, Never>]] = [:]
    private var closedGates: Set<String> = []
    private var isLive = false
    private var lines: [UUID: AsyncStream<MidgarBoardSignal>.Continuation] = [:]
    private let clock: BoardClock

    init(clock: BoardClock) {
        self.clock = clock
    }

    // MARK: What a test sets up

    /// Lets devices listen from now on, or no longer.
    func goLive(_ on: Bool = true) {
        isLive = on
    }

    func isHeard(in id: UUID) -> Bool {
        lines[id] != nil
    }

    func tell(_ signal: MidgarBoardSignal, in id: UUID) {
        lines[id]?.yield(signal)
    }

    func cutLine(to id: UUID) {
        lines.removeValue(forKey: id)?.finish()
    }

    /// Changes one message, as Marcus does when he edits, reacts or takes something back.
    func rewrite(_ seq: Int, in id: UUID, _ change: @Sendable (MidgarBoardMessage) -> MidgarBoardMessage) {
        guard var conversation = conversations[id], let index = conversation.messages.firstIndex(where: { $0.seq == seq }) else {
            return
        }
        conversation.messages[index] = change(conversation.messages[index])
        conversation.touch(seq)
        conversations[id] = conversation
        spread(id, since: conversation.rev - 1)
    }

    private func spread(_ id: UUID, since rev: Int) {
        guard let line = lines[id], let conversation = conversations[id] else {
            return
        }
        var news = wire(conversation)
        news.messages = conversation.messages(since: rev)
        line.yield(.thread(news))
    }

    func fail(_ call: String, with errors: MidgarHTTPError...) {
        failures[call, default: []] += errors
    }

    /// Lets the next answers to a call be lost on the way back, after the board did what it was asked.
    func loseAnswers(to call: String, count: Int = 1) {
        lost[call] = count
    }

    /// Holds the answers to a call back until ``release(_:)``. The board has done its part by then.
    func hold(_ call: String) {
        closedGates.insert(call)
    }

    func release(_ call: String) {
        closedGates.remove(call)
        for gate in gates.removeValue(forKey: call) ?? [] {
            gate.resume()
        }
    }

    func isHolding(_ call: String) -> Bool {
        gates[call]?.isEmpty == false
    }

    func say(_ author: MidgarBoardAuthor, _ text: String = "", event: MidgarBoardEvent? = nil, choices: [String] = [], translation: String? = nil, in id: UUID) {
        guard var conversation = conversations[id] else {
            return
        }
        add(MidgarBoardMessage(seq: conversation.messages.count + 1, author: author, event: event, text: text, translation: translation, choices: choices, at: clock.now), to: &conversation)
        conversation.summary.unread += 1
        conversations[id] = conversation
        spread(id, since: conversation.rev - 1)
    }

    func change(_ id: UUID, _ change: @Sendable (inout Conversation) -> Void) {
        guard var conversation = conversations[id] else {
            return
        }
        change(&conversation)
        conversation.touch()
        conversations[id] = conversation
        spread(id, since: conversation.rev - 1)
    }

    func add(_ conversation: Conversation) {
        conversations[conversation.summary.id] = conversation
    }

    func publish(_ bugs: [MidgarBoardKnownBug]) {
        known = bugs
    }

    func setHelper(to state: MidgarBoardHelper) {
        helper = state
    }

    func remove(_ id: UUID) {
        conversations[id] = nil
    }

    func has(_ id: UUID) -> Bool {
        conversations[id] != nil
    }

    func count(_ call: String) -> Int {
        asked.filter { $0 == call }.count
    }

    // MARK: The service

    func home(language: String?) async throws(MidgarHTTPError) -> MidgarBoardHome {
        languages.append(language)
        try begin("home")
        let answer = MidgarBoardHome(threads: conversations.values.map(\.summary).sorted { $0.updatedAt > $1.updatedAt }, known: known, helper: helper, blocked: isBlocked)
        try await finish("home")
        return answer
    }

    func post(_ letter: MidgarBoardLetter) async throws(MidgarHTTPError) -> MidgarBoardThread {
        try begin("post")
        letters.append(letter)
        var conversation = conversations[letter.thread]
        if conversation == nil {
            guard letter.isOpening else {
                throw .notFound(code: "not_found")
            }
            conversation = Conversation(summary: MidgarBoardSummary(id: letter.id, opening: letter.text, createdAt: clock.now, updatedAt: clock.now), context: letter.context ?? MidgarBoardContext())
        }
        guard var conversation else {
            throw .notFound(code: "not_found")
        }
        if !conversation.messages.contains(where: { $0.id == letter.id }) {
            add(MidgarBoardMessage(seq: conversation.messages.count + 1, id: letter.id, author: .person, text: letter.text, pictures: letter.pictures, at: clock.now, replyTo: letter.replyTo), to: &conversation)
        }
        conversations[letter.thread] = conversation
        let answer = wire(conversation)
        try await finish("post")
        return answer
    }

    func upload(_ data: Data, contentType: String, picture: UUID, thread: UUID) async throws(MidgarHTTPError) {
        try begin("upload")
        guard var conversation = conversations[thread] else {
            throw .notFound(code: "not_found")
        }
        pictures[picture] = data
        conversation.messages = conversation.messages.map { $0.storing(picture) }
        conversation.touch(conversation.messages.first { $0.pictures.contains { $0.id == picture } }?.seq)
        conversations[thread] = conversation
        try await finish("upload")
    }

    func thread(_ id: UUID, since rev: Int) async throws(MidgarHTTPError) -> MidgarBoardThread {
        try begin("thread \(rev)", kind: "thread")
        guard let conversation = conversations[id] else {
            throw .server(status: 410, code: "gone", message: "gone")
        }
        var answer = wire(conversation)
        answer.messages = conversation.messages(since: rev)
        try await finish("thread")
        return answer
    }

    func listen(to thread: UUID, since rev: Int) async -> MidgarBoardLine? {
        guard isLive else {
            return nil
        }
        asked.append("listen \(rev)")
        let (signals, line) = AsyncStream<MidgarBoardSignal>.makeStream()
        lines[thread] = line
        return MidgarBoardLine(signals: signals) { [weak self] in
            Task { await self?.noteTyping() }
        }
    }

    private func noteTyping() {
        asked.append("typing")
    }

    func react(_ reaction: MidgarBoardReaction?, to seq: Int, in thread: UUID) async throws(MidgarHTTPError) -> MidgarBoardThread {
        try begin("react \(reaction?.rawValue ?? "off")", kind: "react")
        guard var conversation = conversations[thread], let index = conversation.messages.firstIndex(where: { $0.seq == seq }) else {
            throw .notFound(code: "not_found")
        }
        conversation.messages[index].mine = reaction
        conversation.touch(seq)
        conversations[thread] = conversation
        var answer = wire(conversation)
        answer.messages = [conversation.messages[index]]
        try await finish("react")
        return answer
    }

    func delete(_ thread: UUID) async throws(MidgarHTTPError) {
        try begin("delete")
        guard conversations.removeValue(forKey: thread) != nil else {
            throw .notFound(code: "not_found")
        }
        try await finish("delete")
    }

    func seen(_ thread: UUID, upTo seq: Int) async throws(MidgarHTTPError) {
        try begin("seen")
        seen[thread] = seq
        conversations[thread]?.summary.unread = 0
        try await finish("seen")
    }

    func settle(_ thread: UUID, _ outcome: MidgarBoardOutcome, version: String?) async throws(MidgarHTTPError) -> MidgarBoardThread {
        try begin("settle")
        outcomes.append("\(outcome.rawValue) \(version ?? "-")")
        guard var conversation = conversations[thread] else {
            throw .server(status: 410, code: "gone", message: "gone")
        }
        add(MidgarBoardMessage(seq: conversation.messages.count + 1, author: .board, event: outcome == .gone ? .solved : .reopened, text: outcome == .gone ? "" : version ?? "", at: clock.now), to: &conversation)
        conversation.summary.status = outcome == .gone ? .solved : .open
        conversations[thread] = conversation
        let answer = wire(conversation)
        try await finish("settle")
        return answer
    }

    func facts(_ facts: MidgarBoardFacts, thread: UUID) async throws(MidgarHTTPError) {
        try begin("facts")
        self.facts[thread] = facts
        try await finish("facts")
    }

    func setHelper(_ on: Bool, thread: UUID?) async throws(MidgarHTTPError) -> MidgarBoardHelper {
        try begin("helper \(on ? "on" : "off")\(thread == nil ? "" : " here")", kind: "helper")
        helper = on ? .on : .off
        if on, let thread {
            conversations[thread]?.isWriting = true
            conversations[thread]?.pollAfter = 2
        }
        let answer = helper
        try await finish("helper")
        return answer
    }

    func setMeToo(_ on: Bool, bug: Int, language: String?) async throws(MidgarHTTPError) -> [MidgarBoardKnownBug] {
        languages.append(language)
        try begin("me too")
        known = known.map { $0.id == bug ? $0.counting(on) : $0 }
        let answer = known
        try await finish("me too")
        return answer
    }

    func picture(_ id: UUID, thread: UUID) async throws(MidgarHTTPError) -> Data {
        try begin("picture")
        guard let data = pictures[id] else {
            throw .notFound(code: "not_found")
        }
        try await finish("picture")
        return data
    }

    private func wire(_ conversation: Conversation) -> MidgarBoardThread {
        MidgarBoardThread(
            summary: conversation.summary,
            context: conversation.context,
            messages: Array(conversation.messages.suffix(20)),
            helper: helper,
            isWriting: conversation.isWriting,
            pollAfter: conversation.pollAfter,
            rev: max(conversation.rev, conversation.messages.count),
            marcusSeq: conversation.marcusSeq
        )
    }

    private func add(_ message: MidgarBoardMessage, to conversation: inout Conversation) {
        conversation.messages.append(message)
        conversation.touch(message.seq)
        conversation.summary.last = MidgarBoardSummary.Last(author: message.author, event: message.event, text: message.text, at: message.at)
        conversation.summary.updatedAt = message.at
    }

    private func begin(_ call: String, kind: String? = nil) throws(MidgarHTTPError) {
        asked.append(call)
        let kind = kind ?? call
        if var queue = failures[kind], !queue.isEmpty {
            let failure = queue.removeFirst()
            failures[kind] = queue
            throw failure
        }
    }

    private func finish(_ call: String) async throws(MidgarHTTPError) {
        if closedGates.contains(call) {
            await withCheckedContinuation { gates[call, default: []].append($0) }
        }
        if let left = lost[call], left > 0 {
            lost[call] = left - 1
            throw .timeout
        }
    }
}

/// The folder everything on disk goes into while these tests run. It goes when they end, because a model can save once more
/// after its own test has cleaned up.
enum BoardTestFolder {
    static let all: URL = {
        atexit { try? FileManager.default.removeItem(at: BoardTestFolder.place) }
        return place
    }()

    private static var place: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("board-tests-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
    }

    static func new() -> URL {
        all.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }
}

/// Everything around the board on one pretend device.
@MainActor
final class BoardWorld {
    let clock = BoardClock()
    let board: PretendBoard
    let directory: URL
    var device: PretendDevice
    private(set) var model: MidgarBoardModel
    let connections = PretendConnections()
    let days = PretendSignal()
    let app: String
    let audience: MidgarBoardConfiguration.Audience
    let version: String?

    init(app: String = "solar-beam", audience: MidgarBoardConfiguration.Audience = .everyone, version: String? = "2.4.0", device: PretendDevice = PretendDevice()) {
        self.app = app
        self.audience = audience
        self.version = version
        self.device = device
        board = PretendBoard(clock: clock)
        directory = BoardTestFolder.new()
        model = Self.model(app: app, board: board, clock: clock, directory: directory, connections: connections, days: days, audience: audience, version: version, device: device)
        model.start()
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    /// The app closes and opens again: the disk and the board are the same, the memory is not.
    func relaunch() async {
        await model.saved()
        killAndRelaunch()
    }

    /// The same, with only what had already reached the disk.
    func killAndRelaunch() {
        model = Self.model(app: app, board: board, clock: clock, directory: directory, connections: connections, days: days, audience: audience, version: version, device: device)
        model.start()
    }

    private static func model(
        app: String,
        board: PretendBoard,
        clock: BoardClock,
        directory: URL,
        connections: PretendConnections,
        days: PretendSignal,
        audience: MidgarBoardConfiguration.Audience,
        version: String?,
        device: PretendDevice
    ) -> MidgarBoardModel {
        let surroundings = MidgarBoardSurroundings(
            facts: {
                MidgarBoardContext(version: version, build: "88", channel: .appStore, system: "iOS 27.1", device: "iPhone18,4", language: "fi", connection: "wifi")
            },
            language: "fi",
            version: version,
            read: device.read,
            translate: device.translate,
            prepare: { $0.isEmpty ? nil : MidgarPictureFit.Fitted(data: $0, width: 30, height: 60) },
            listing: device.listing,
            isOnline: { connections.isOnline },
            connections: { connections.returns() },
            days: { days.listen() },
            now: { clock.now },
            sleep: { try await clock.sleep($0) }
        )
        return MidgarBoardModel(
            configuration: MidgarBoardConfiguration(client: MidgarHTTPClient(configuration: MidgarHTTPConfiguration(appID: app, tokenProvider: nil)), audience: audience, plan: { "pro" }),
            service: board,
            store: MidgarBoardStore(appID: app, directory: directory, caches: directory.appendingPathComponent("caches"), now: { clock.now }),
            surroundings: surroundings
        )
    }

    /// Sends a report and waits until the board has all of it.
    func report(_ text: String = "The clock is wrong", pictures: [MidgarBoardPicture] = []) async throws -> UUID {
        let id = try #require(model.send(MidgarBoardDraft(text: text, pictures: pictures)))
        try await until("the report arrived") { self.model.record.letters.isEmpty && self.model.delivering == nil }
        return id
    }

    func rows(_ id: UUID) -> [MidgarBoardRow] {
        model.conversation(id)?.rows ?? []
    }

    func delivery(_ letter: UUID, in id: UUID) -> MidgarBoardDelivery? {
        for row in rows(id) where row.id == .written(letter) {
            if case .bubble(let bubble) = row.content {
                return bubble.delivery
            }
        }
        return nil
    }
}

/// What the device around the board can do.
struct PretendDevice: Sendable {
    var read: @Sendable (String) async -> MidgarBoardFacts? = { _ in nil }
    var translate: @Sendable (String, String) async -> String? = { _, _ in nil }
    var listing: @Sendable () async -> MidgarAppStoreLookup.Listing? = { nil }
}

/// Something that happens to the device when a test says so, told to everyone who listens.
///
/// Unchecked because the model asks from any task; the lock guards the listeners.
final class PretendSignal: @unchecked Sendable {
    private let lock = NSLock()
    private var listeners: [AsyncStream<Void>.Continuation] = []

    func listen() -> AsyncStream<Void> {
        AsyncStream { continuation in
            lock.withLock { listeners.append(continuation) }
        }
    }

    func fire() {
        for listener in lock.withLock({ listeners }) {
            listener.yield()
        }
    }
}

/// The device's connection, as a test turns it off and on.
///
/// Unchecked because the model asks from any task; the lock guards what changes.
final class PretendConnections: @unchecked Sendable {
    private let lock = NSLock()
    private let back = PretendSignal()
    private var online = true

    var isOnline: Bool {
        lock.withLock { online }
    }

    func returns() -> AsyncStream<Void> {
        back.listen()
    }

    func drop() {
        lock.withLock { online = false }
    }

    func comeBack() {
        lock.withLock { online = true }
        back.fire()
    }
}

struct NeverHappened: Error, CustomStringConvertible {
    let description: String
}

/// Waits for something the model does on its own, at most a few seconds.
@MainActor
func until(_ what: String, _ isTrue: @MainActor () async -> Bool) async throws {
    for _ in 0..<4_000 {
        if await isTrue() {
            return
        }
        try await Task.sleep(for: .milliseconds(1))
    }
    throw NeverHappened(description: "never happened: \(what)")
}

/// Gives everything that is under way the time to finish, to show that something does not happen.
@MainActor
func calm() async throws {
    try await Task.sleep(for: .milliseconds(60))
}

extension MidgarBoardModel {
    /// The news, noted as told, as a banner does it.
    func takeNews() -> MidgarBoardNews? {
        guard let news else {
            return nil
        }
        newsWasTold()
        return news
    }
}
