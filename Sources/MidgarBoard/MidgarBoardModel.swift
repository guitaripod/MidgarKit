import Foundation
import MidgarCore

/// Everything the bug board knows and does on a device, apart from how it looks. One model serves every screen of an app.
///
/// What a person writes is on disk before the first attempt to send it and stays there until the board has all of it. Messages, deletions and the answer about the helper leave one after another, so nothing overtakes what it depends on, and whatever cannot leave now goes by itself later. The last answers of the service are kept too, so the board opens with something on it even without a connection.
@MainActor
public final class MidgarBoardModel {
    /// The longest message the board takes, in Unicode scalars, which is how the service counts.
    public static let maximumCharacters = 4_000
    /// The most pictures of one message.
    public static let maximumPictures = 4
    /// The most pictures of one conversation.
    public static let maximumPicturesOfConversation = 12

    private struct Observer {
        weak var owner: AnyObject?
        let change: @MainActor () -> Void
    }

    public let configuration: MidgarBoardConfiguration
    let service: any MidgarBoardServing
    let store: MidgarBoardStore
    let surroundings: MidgarBoardSurroundings

    var record = MidgarBoardRecord()
    /// Whether the record of the last run was read. Nothing is written before that.
    private(set) var isLoaded = false
    /// Whether the app is on screen.
    var isActive = true
    /// The facts of the device that go along with a report, once they are gathered.
    var alongside: MidgarBoardContext?
    var listing: MidgarAppStoreLookup.Listing?
    var listedAt: Date?

    /// The letter on the wire.
    var sending: UUID?
    /// What held the last delivery up.
    var trouble: MidgarBoardTrouble?
    var failures = 0
    var delivering: Task<Void, Never>?
    var returning: Task<Void, Never>?

    /// The conversation on screen.
    var followed: UUID?
    var following: Task<Void, Never>?
    var glancing: Task<Void, Never>?
    /// The open line to the conversation on screen, and what listens to it.
    var line: MidgarBoardLine?
    var listening: Task<Void, Never>?
    /// How often in a row the line broke, for the pause before the next try.
    var brokenLines = 0
    /// When the person's typing was last passed on.
    var typedAt: Date?
    /// Where Marcus is typing right now, until his words or a few seconds end it.
    var marcusTypes: UUID?
    var marcusRests: Task<Void, Never>?
    /// The first message of the followed conversation the person had not seen when they opened it.
    var firstUnseen: [UUID: Int] = [:]
    /// What kept a conversation from being read, for one that is not here yet.
    var readingTrouble: [UUID: MidgarBoardTrouble] = [:]
    /// When the service was last told how far the person read, so that an answer older than that is no reason to say it again.
    var toldSeenAt: [UUID: Date] = [:]
    /// When conversations of this run reached the service, for an answer that left before they did.
    var bornAt: [UUID: Date] = [:]
    /// When the service last said whether the helper may read, for the same reason.
    var helperNotedAt: Date?
    var translations: [UUID: [Int: String]] = [:]
    var translating: Set<UUID> = []
    var fetching: [UUID: Task<Data?, Never>] = [:]

    var refreshing: Task<Void, Never>?
    /// What kept the first screen from being brought up to date.
    public internal(set) var homeTrouble: MidgarBoardTrouble?

    private var observers: [Observer] = []
    private var isTelling = false
    private var loading: Task<Void, Never>?
    private var watching: [Task<Void, Never>] = []
    private var savingDrafts: Task<Void, Never>?
    private var saves = 0

    public convenience init(configuration: MidgarBoardConfiguration) {
        self.init(
            configuration: configuration,
            service: MidgarBoardService(client: configuration.client),
            store: MidgarBoardStore(appID: configuration.client.appID),
            surroundings: .live
        )
    }

    init(configuration: MidgarBoardConfiguration, service: any MidgarBoardServing, store: MidgarBoardStore, surroundings: MidgarBoardSurroundings) {
        self.configuration = configuration
        self.service = service
        self.store = store
        self.surroundings = surroundings
    }

    deinit {
        watching.forEach { $0.cancel() }
        returning?.cancel()
        following?.cancel()
        glancing?.cancel()
        listening?.cancel()
        marcusRests?.cancel()
    }

    /// Reads what the last run left and goes on with it. Call it once at launch; it returns at once.
    public func start() {
        guard loading == nil else {
            return
        }
        loading = Task { [weak self, store] in
            let last = await store.open()
            self?.takeUp(last)
        }
        watch(surroundings.connections()) { $0.connected() }
        watch(surroundings.days()) { $0.changed() }
        watchForDeletedIdentity()
    }

    /// Waits until what the last run left is here.
    public func ready() async {
        start()
        await loading?.value
    }

    /// Tells `owner` about every change of the model for as long as it lives. Several changes in a row are told once.
    public func observe(_ owner: AnyObject, _ change: @escaping @MainActor () -> Void) {
        observers.append(Observer(owner: owner, change: change))
    }

    func changed() {
        guard !isTelling else {
            return
        }
        isTelling = true
        Task { [weak self] in
            self?.tell()
        }
    }

    private func tell() {
        isTelling = false
        observers.removeAll { $0.owner == nil }
        for observer in observers {
            observer.change()
        }
    }

    /// Goes on from the last run's record, with what the person did before it was read.
    private func takeUp(_ last: MidgarBoardRecord) {
        let early = record
        record = last
        record.letters += early.letters
        record.drafts.merge(early.drafts) { _, new in new }
        record.choice = early.choice ?? last.choice
        isLoaded = true
        changed()
        deliver()
    }

    /// Writes the record as it is now, after whatever is being written.
    func persist() {
        guard isLoaded else {
            return
        }
        Task {
            await saved()
        }
    }

    /// Writes the record as it is now and waits for the disk.
    func saved() async {
        guard isLoaded else {
            return
        }
        saves += 1
        await store.save(record, number: saves)
    }

    /// Does something each time a stream yields, for as long as the board lives.
    private func watch(_ stream: AsyncStream<Void>, _ react: @escaping @MainActor (MidgarBoardModel) -> Void) {
        watching.append(Task { [weak self] in
            for await _ in stream {
                self.map(react)
            }
        })
    }

    private func connected() {
        failures = 0
        deliver()
        if followed != nil, line == nil {
            brokenLines = 0
            follow(after: 0)
        }
    }

    /// Forgets everything once the Midgar ID behind it is deleted. The board lives as long as the app, and so does its interest.
    private func watchForDeletedIdentity() {
        let appID = configuration.client.appID
        _ = NotificationCenter.default.addObserver(forName: MidgarIdentity.didDeleteNotification, object: nil, queue: nil) { [weak self] note in
            guard note.object as? String == appID else {
                return
            }
            Task { @MainActor in
                await self?.erase()
            }
        }
    }

    /// Forgets everything about the person. When the board may ask about screenshots is a matter of this device and stays.
    func erase() async {
        await ready()
        hangUp()
        for task in [delivering, returning, following, glancing, savingDrafts, refreshing] {
            task?.cancel()
        }
        fetching.values.forEach { $0.cancel() }
        refreshing = nil
        let nudges = record.nudges
        record = MidgarBoardRecord()
        record.nudges = nudges
        (sending, trouble, followed, homeTrouble) = (nil, nil, nil, nil)
        (firstUnseen, readingTrouble, toldSeenAt, bornAt, translations) = ([:], [:], [:], [:], [:])
        changed()
        saves += 1
        await store.erase(number: saves)
        MidgarBoardLog.info("the Midgar ID was deleted, and the board forgot it")
    }
}

// MARK: - What is being written

extension MidgarBoardModel {
    /// What the person began to write in a conversation, or for a new one.
    public func draft(in conversation: UUID? = nil) -> MidgarBoardDraft {
        record.drafts[MidgarBoardRecord.key(conversation)] ?? MidgarBoardDraft()
    }

    /// Remembers what the person is writing. Called on every keystroke; the disk is asked once they pause.
    public func keep(_ draft: MidgarBoardDraft, in conversation: UUID? = nil) {
        guard draft != self.draft(in: conversation) else {
            return
        }
        if let conversation, draft.text != self.draft(in: conversation).text, !draft.words.isEmpty {
            tellTyping(in: conversation)
        }
        record.drafts[MidgarBoardRecord.key(conversation)] = draft.isEmpty ? nil : draft
        savingDrafts?.cancel()
        savingDrafts = Task { [weak self, sleep = surroundings.sleep] in
            guard (try? await sleep(.milliseconds(600))) != nil else {
                return
            }
            await self?.saved()
        }
    }

    /// Takes a picture in for a message: made smaller, without where and when it was taken, and kept until the board has it. Nil when it is not a picture or the disk is full.
    public func add(_ data: Data) async -> MidgarBoardPicture? {
        guard configuration.audience == .everyone, let prepared = await surroundings.prepare(data) else {
            return nil
        }
        let picture = MidgarBoardPicture(id: UUID(), width: prepared.width, height: prepared.height)
        return await store.add(prepared.data, for: picture.id) ? picture : nil
    }

    /// Drops a picture the person took out of what they are writing.
    public func drop(_ picture: MidgarBoardPicture) {
        Task { [store] in
            await store.discard(picture.id)
        }
    }

    /// Gathers what goes along with a report, so that the person can read it before they send one.
    public func gather() async {
        var facts = await surroundings.facts()
        facts.plan = await configuration.plan()
        alongside = configuration.audience == .everyone ? facts : facts.forKids
        changed()
    }
}

// MARK: - Speaking up after a screenshot

extension MidgarBoardModel {
    /// Whether the board may ask about the screenshot the person just took.
    public var mayAskAboutScreenshot: Bool {
        isLoaded && configuration.audience == .everyone && !isBlocked && record.nudges.mayShow(at: surroundings.now())
    }

    /// Notes that it asked.
    public func askedAboutScreenshot() {
        record.nudges.show(at: surroundings.now())
        persist()
    }

    /// Notes what came of asking.
    public func screenshotQuestionEnded(_ outcome: MidgarBoardNudges.Outcome) {
        record.nudges.end(outcome)
        persist()
    }
}
