import Foundation

/// Anonymous product analytics for a Midgar app (D7). Events are queued, kept on disk and sent in batches to `POST /v1/signals/events`.
///
/// Nothing identifying is sent: no Midgar ID, no device id, no `Authorization` header. A body holds only the event names, the props callers pass, which are strings (cut to 64 characters), integers, doubles and booleans, and a random number made for that one batch. The server keeps daily counts per app, event and platform.
///
/// Sending rules:
/// - A batch holds at most 50 events and 32 KB. It keeps its number, and nothing is added to it, until the server answers, across launches too, so a batch whose answer got lost is sent again and still counted once. The server remembers a number for 90 days.
/// - Nothing leaves before the disk holds it with its number and its ledger entries. An install that cannot keep what it said would say it again at every launch, so while the disk refuses it says nothing.
/// - Events that were never sent go first, in a batch of their own, and only then the batch that went unanswered the longest ago. On a network that swallows every answer each event is still counted, once.
/// - Events are sent when the app leaves the foreground (``sendBeforeSuspension()``), 10 seconds after the first event of a run, when 20 are queued, and every 60 seconds while any are waiting. Automatic requests are at least 10 seconds apart.
/// - The queue holds 500 events; the oldest go first when it is full. It is saved to a file in Application Support (``MidgarStateFile``) at most 5 seconds after it changes and whenever a batch leaves it or ``flush()`` runs, so unsent events survive a relaunch.
/// - Offline, a timeout or a 5xx keeps the events. When the request certainly never left the device they go back among the ones never sent. The next automatic attempt comes a minute later, then two, four and so on up to an hour while they keep failing; leaving the foreground always tries. A 429 keeps them and waits for `Retry-After` (60 seconds when it is missing, at most an hour). Any other 4xx drops the batch and logs once.
/// - An event an install sends once a day, week or month and that could not go out in its period counts in the one it is sent in, unless the install has already sent it there (``carryOver()``). One that went out without an answer is not sent again once its period is over. The server dates an event by the day it arrives, so sending both would count the install twice.
/// - A `signals` kill switch in the app's ``MidgarConfig``, or the person turning ``isEnabled`` off, turns ``record(_:props:)`` and ``send(_:)`` into no-ops and empties the queue.
/// - Only an App Store install sends: before its first request, and before a crash card is queued, the instance asks where the run came from (``MidgarSignalsInstallSource``), and a simulator, a `DEBUG` build, a bundle with no store receipt or an install StoreKit places off production empties the queue and stops recording, so the developer's own use never reaches the counts.
///
/// ``send(_:)`` is the way to send an event: it takes a generated ``MidgarSignal``, enforces on the device how often the registry lets one install send it, and stamps the install's cohort where the registry asks for it.
///
/// An app that calls ``configure(configuration:config:directory:appVersion:)`` at launch has nothing more to call: its instance follows the app in and out of the foreground (``followForeground()``).
public actor MidgarSignals {
    /// The ``MidgarConfig`` kill key that stops signals.
    public static let killSwitchKey = "signals"

    private struct Entry {
        let sequence: UInt64
        let queued: MidgarQueuedEvent

        var event: MidgarSignalEvent {
            queued.event
        }

        func moved(to delivery: MidgarQueuedEvent.Delivery) -> Entry {
            Entry(sequence: sequence, queued: queued.moved(to: delivery))
        }
    }

    /// The events of one request, all at the same stage of their delivery.
    private struct Batch {
        let delivery: MidgarQueuedEvent.Delivery
        let entries: [Entry]
        /// Whether this is its first try, so that no earlier one can have reached the server.
        let isNew: Bool
    }

    private enum Outcome {
        case delivered
        case dropped(status: Int, code: String?)
        /// No answer came. The server may have counted the batch.
        case unanswered
        /// The batch never left the device: there was no connection, or the disk would not keep it first.
        case unsent
        case rateLimited(retryAfter: TimeInterval)

        var allowsNextBatch: Bool {
            switch self {
            case .delivered, .dropped: return true
            case .unanswered, .unsent, .rateLimited: return false
            }
        }

        /// Whether nothing usable came back, so the next automatic request waits longer.
        var isFailure: Bool {
            switch self {
            case .unanswered, .unsent: return true
            case .delivered, .dropped, .rateLimited: return false
            }
        }
    }

    /// The registry slug the app configured signals with, which is also the `X-App-ID` of its requests.
    public nonisolated let appID: String

    private let client: MidgarHTTPClient
    private let configProvider: @Sendable () -> MidgarConfig
    let store: MidgarSignalsStore
    let consent: MidgarSignalsConsent
    nonisolated let lab: MidgarLab
    let installDate: @Sendable () -> Date?
    let policy: MidgarSignalsPolicy
    private let isTestInstallProvider: @Sendable () async -> Bool
    private var isTestInstall: Bool?
    private var installSourceTask: Task<Bool, Never>?
    private let platform: String
    private nonisolated let appVersion: String?
    let now: @Sendable () -> Date
    private let sleep: @Sendable (Duration) async throws -> Void
    private let logger: @Sendable (String) -> Void
    private var queue: [Entry]
    var install: InstallState?
    var periodKeys: MidgarSignalPeriodKeys?
    var queueIsDirty = false
    var ledgerIsDirty = false
    var context: MidgarSignalsContext?
    var contextIsDirty = false
    /// True when this run is the first to keep context for the install.
    var startedContextThisRun = false
    var persistTask: Task<Void, Never>?
    /// How many times the queue or the ledger was written to disk. Tests read it to prove `send` does not write per call.
    private(set) var writeCount = 0
    private var nextSequence: UInt64
    private var flushTask: Task<Void, Never>?
    private var timer: Task<Void, Never>?
    private var timerFireDate: Date?
    private var timerGeneration: UInt64 = 0
    private var lastAttempt: Date?
    private var blockedUntil: Date?
    /// How many requests in a row did not get through: offline, timed out or answered with a server error.
    private var failures = 0
    /// When each batch without an answer was last sent, as the count of requests at the time.
    private var lastTries: [MidgarQueuedEvent.Delivery: Int] = [:]
    private var tries = 0
    private var hasLoggedDrop = false
    private var retainedObjects: [AnyObject] = []
    /// True once this instance subscribed to MetricKit, so a second call cannot subscribe it twice and report every payload twice.
    var isCollectingMetrics = false
    /// True while crash cards are being sent, so a card that comes in the meantime does not start a second round over the same ones.
    var isSendingCards = false
    /// True while a crash reply is being chosen or shown, so a return to the foreground in the meantime cannot show a second one.
    var isOfferingCrashReply = false
    /// True once this run found no reported crash or freeze on disk and sent none since, so a return to the foreground reads no file at all.
    var hasNoCrashReports = false
    /// Asks the App Store which version of this app it offers and where its page is.
    let appStore: MidgarAppStoreLookup
    /// Who shows crash replies: the presenter MidgarUI installs, or none.
    let crashReplyPresenter: @Sendable () -> MidgarCrashReplyPresenter.Present?

    /// - Parameters:
    ///   - configuration: Where and as which app to send. Its token provider is ignored: signals requests never carry `Authorization`.
    ///   - config: The app's current remote config, read for the `signals` kill switch. Pass `{ store.current }` from a ``MidgarConfigStore``.
    ///   - directory: Where the queue file lives. Defaults to `<Application Support>/Midgar`.
    ///   - appVersion: Sent as `X-App-Version`. Defaults to the host bundle's `CFBundleShortVersionString`.
    ///   - logger: Receives one line when a batch is dropped. Never receives event contents.
    public init(
        configuration: MidgarHTTPConfiguration,
        config: @escaping @Sendable () -> MidgarConfig = { MidgarConfig() },
        directory: URL? = nil,
        appVersion: String? = nil,
        logger: @escaping @Sendable (String) -> Void = { MidgarLog.notice($0, category: .network) }
    ) {
        self.init(
            configuration: configuration,
            config: config,
            directory: directory,
            appVersion: appVersion ?? MidgarSignalsPlatform.bundleVersion(),
            installDate: { MidgarSignalsInstallDate.ofThisApp() },
            isTestInstall: { await MidgarTestInstall.shared.isTest() },
            logger: logger,
            policy: .standard,
            platform: MidgarSignalsPlatform.current,
            now: { Date() },
            sleep: { try await Task.sleep(for: $0) }
        )
    }

    init(
        configuration: MidgarHTTPConfiguration,
        config: @escaping @Sendable () -> MidgarConfig,
        directory: URL?,
        appVersion: String?,
        installDate: @escaping @Sendable () -> Date? = { MidgarSignalsInstallDate.ofThisApp() },
        isTestInstall: @escaping @Sendable () async -> Bool = { false },
        logger: @escaping @Sendable (String) -> Void,
        policy: MidgarSignalsPolicy,
        platform: String,
        appStore: MidgarAppStoreLookup = .live,
        crashReplyPresenter: @escaping @Sendable () -> MidgarCrashReplyPresenter.Present? = { MidgarCrashReplyPresenter.current },
        now: @escaping @Sendable () -> Date,
        sleep: @escaping @Sendable (Duration) async throws -> Void
    ) {
        let store = MidgarSignalsStore(directory: directory, appID: configuration.appID)
        let saved = store.load()
        self.appID = configuration.appID
        self.client = MidgarHTTPClient(configuration: configuration.settingTokenProvider(nil))
        self.configProvider = config
        self.store = store
        self.consent = MidgarSignalsConsent(store: store)
        self.lab = MidgarLab(store: store)
        self.installDate = installDate
        self.policy = policy
        self.isTestInstallProvider = isTestInstall
        self.platform = platform
        self.appStore = appStore
        self.crashReplyPresenter = crashReplyPresenter
        self.appVersion = appVersion
        self.now = now
        self.sleep = sleep
        self.logger = logger
        self.queue = saved.enumerated().map { Entry(sequence: UInt64($0.offset), queued: $0.element) }
        self.nextSequence = UInt64(saved.count)
        if !saved.isEmpty {
            Task { await self.scheduleSavedEvents() }
        }
    }

    /// The number of events the server has not acknowledged: the ones waiting to be sent and the ones sent without an answer.
    public var pendingCount: Int {
        queue.count
    }

    /// Queues one event as it is, with no uniqueness and no cohort. Prefer ``send(_:)``. Does nothing while the kill switch is on or ``isEnabled`` is off, and empties the queue.
    ///
    /// - Parameters:
    ///   - name: An event name from the signals schema. The server drops names it does not know.
    ///   - props: The event's props, only the ones the schema lists for that name.
    public func record(_ name: String, props: [String: MidgarSignalValue] = [:]) {
        guard !isSuppressed else {
            clearQueue()
            return
        }
        guard let event = MidgarSignalEvent(name: name, props: props) else {
            return
        }
        enqueue(event)
    }

    /// Appends an event that passed every check, with its ledger entry when it counts once a day, week or month. The queue file follows within ``MidgarSignalsPolicy/persistInterval`` seconds, not on every call.
    func enqueue(_ event: MidgarSignalEvent, claim: MidgarSignalClaim? = nil) {
        queue.append(Entry(sequence: nextSequence, queued: MidgarQueuedEvent(event: event, claim: claim)))
        nextSequence += 1
        if queue.count > policy.maximumQueued {
            queue.removeFirst(queue.count - policy.maximumQueued)
        }
        queueIsDirty = true
        schedulePersist()
        if queue.count >= policy.flushThreshold {
            beginFlush(explicit: false)
        }
        scheduleRegularFlush()
    }

    /// Sends everything queued now, batch after batch, and returns when the queue is empty or a batch could not be sent. ``sendBeforeSuspension()`` calls it when the app leaves the foreground. It ignores the spacing of automatic requests, a failed one's wait included, but still waits out a `Retry-After`. It also writes the queue and the uniqueness ledger to disk.
    public func flush() async {
        releaseDueStories()
        persistPending()
        while let running = flushTask {
            await running.value
        }
        if let task = beginFlush(explicit: true) {
            await task.value
        }
    }

    /// Keeps an object alive for the life of the instance, such as the MetricKit subscriber.
    func retain(_ object: AnyObject) {
        retainedObjects.append(object)
    }

    /// Waits for the flush in flight, if any. Tests use it to observe the end of a threshold or timer flush.
    func waitForIdle() async {
        while let running = flushTask {
            await running.value
        }
    }

    var isKilled: Bool {
        configProvider().isKilled(Self.killSwitchKey)
    }

    /// The kill switch, readable from any thread.
    nonisolated var isKilledNow: Bool {
        configProvider().isKilled(Self.killSwitchKey)
    }

    /// The app's remote config as it stands, readable from any thread.
    nonisolated func currentConfig() -> MidgarConfig {
        configProvider()
    }

    /// True while nothing may be recorded: the remote kill switch is on, the person turned usage counts off, or this is not an App Store install (see ``MidgarSignalsInstallSource``).
    var isSuppressed: Bool {
        !consent.isEnabled || isKilled || isTestInstall == true
    }

    func clearQueue() {
        guard !queue.isEmpty else {
            return
        }
        queue.removeAll()
        persistQueueNow()
    }

    /// Empties the queue and removes its file, even when the queue in memory is already empty and only an earlier run left the file.
    func discardQueue() {
        queue.removeAll()
        persistQueueNow()
    }

    /// Writes the queue at once, and the ledger too if it changed, so a relaunch never finds a sent event still queued or a queued one forgotten.
    private func persistQueueNow() {
        queueIsDirty = true
        persistPending()
    }

    /// Arms the one write that follows a change, unless one is already armed. The task holds the actor weakly, so an instance that goes away takes its pending write with it.
    func schedulePersist() {
        guard persistTask == nil else {
            return
        }
        let delay = policy.persistInterval
        persistTask = Task(priority: .utility) { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else {
                return
            }
            await self?.persistPending()
        }
    }

    /// Writes whatever changed since the last write: the queue file, the ledger with the entries of passed periods pruned, and the context. Returns false when the disk refused the queue or the ledger, which are then written with the next change.
    @discardableResult
    func persistPending() -> Bool {
        persistTask?.cancel()
        persistTask = nil
        if queueIsDirty {
            writeCount += 1
            queueIsDirty = !store.save(queue.map(\.queued))
        }
        if ledgerIsDirty, install != nil {
            writeCount += 1
            install?.ledger.prune(keeping: currentPeriodKeys(at: now()))
            if let state = install {
                ledgerIsDirty = !state.ledgerStore.save(state.ledger)
            }
        }
        if contextIsDirty, let context {
            contextIsDirty = false
            writeCount += 1
            MidgarSignalsContextStore(store: store).save(context)
        }
        return !queueIsDirty && !ledgerIsDirty
    }

    private func scheduleSavedEvents() {
        scheduleRegularFlush()
    }

    /// Arms the timer for the next automatic flush: soon after a run's first event, a regular interval later once a request was made, and never before the wait of a failed or limited one is over.
    private func scheduleRegularFlush() {
        let delay = lastAttempt == nil ? policy.firstFlushDelay : policy.flushInterval
        scheduleTimer(after: max(delay, waitBeforeSending(explicit: false)))
    }

    /// Starts a flush task when one may run now: not killed, nothing in flight, events waiting, and the spacing and `Retry-After` waits over. Otherwise schedules the timer for the end of the wait.
    @discardableResult
    private func beginFlush(explicit: Bool) -> Task<Void, Never>? {
        if isSuppressed {
            clearQueue()
            return nil
        }
        guard flushTask == nil, !queue.isEmpty else {
            return nil
        }
        let wait = waitBeforeSending(explicit: explicit)
        if wait > 0 {
            scheduleTimer(after: wait)
            return nil
        }
        let task = Task { await self.performFlush(drainAll: explicit) }
        flushTask = task
        return task
    }

    /// Seconds until a request may go out: the rest of a `Retry-After`, and for automatic requests the rest of the spacing.
    private func waitBeforeSending(explicit: Bool) -> TimeInterval {
        let current = now()
        var wait: TimeInterval = 0
        if let blockedUntil {
            wait = max(wait, blockedUntil.timeIntervalSince(current))
        }
        if !explicit, let lastAttempt {
            wait = max(wait, automaticSpacing - current.timeIntervalSince(lastAttempt))
        }
        return wait
    }

    /// Seconds between two automatic requests: the policy's spacing while they get through, and after one that did not, the regular interval doubled for each failure before it, an hour at most.
    private var automaticSpacing: TimeInterval {
        guard failures > 0 else {
            return policy.minimumSpacing
        }
        return min(policy.flushInterval * pow(2, Double(failures - 1)), policy.maximumRetryAfter)
    }

    /// Arms the timer unless one is already due sooner.
    private func scheduleTimer(after delay: TimeInterval) {
        let fireDate = now().addingTimeInterval(delay)
        if timer != nil, let existing = timerFireDate, existing <= fireDate {
            return
        }
        cancelTimer()
        timerGeneration += 1
        let generation = timerGeneration
        timerFireDate = fireDate
        let sleep = sleep
        timer = Task {
            do {
                try await sleep(.seconds(delay))
            } catch {
                return
            }
            self.timerFired(generation)
        }
    }

    private func timerFired(_ generation: UInt64) {
        guard generation == timerGeneration else {
            return
        }
        timer = nil
        timerFireDate = nil
        beginFlush(explicit: false)
    }

    private func performFlush(drainAll: Bool) async {
        await resolveInstallSource()
        var outcome = Outcome.delivered
        repeat {
            if isSuppressed {
                clearQueue()
                break
            }
            carryOver()
            guard let batch = nextBatch() else {
                break
            }
            lastAttempt = now()
            outcome = await send(batch)
            settle(batch, outcome)
        } while drainAll && outcome.allowsNextBatch && !queue.isEmpty
        flushTask = nil
        scheduleFollowUp(after: outcome)
    }

    /// Asks once whether this is an App Store install, and logs once when it is not. Every caller waits on the same
    /// question, so a flush and a crash card arriving together never ask twice or read two answers.
    func resolveInstallSource() async {
        if isTestInstall != nil {
            return
        }
        let asking = installSourceTask ?? Task { await isTestInstallProvider() }
        installSourceTask = asking
        let answer = await asking.value
        installSourceTask = nil
        guard isTestInstall == nil else {
            return
        }
        isTestInstall = answer
        if answer {
            logger("signals: not an App Store install, usage counts are not sent")
        }
    }

    /// Moves the queued events whose day, week or month is over into the current one, and drops those the install has already sent there. An event that says the install was active on Monday and could not go out before Wednesday would otherwise be a second one for Wednesday.
    ///
    /// One that was sent without an answer is dropped with its period. The server may have counted it on Monday, and if it did not, the batch it comes again in would count it on Wednesday, which gets one of its own as soon as the install is active.
    private func carryOver() {
        let keys = currentPeriodKeys(at: now())
        guard queue.contains(where: { !Self.isCurrent($0.queued.claim, in: keys) }) else {
            return
        }
        queue = queue.compactMap { entry in
            guard let past = entry.queued.claim, !keys.isCurrent(past.mark) else {
                return entry
            }
            let current = MidgarSignalClaim(key: past.key, mark: keys.current(inPlaceOf: past.mark))
            guard entry.queued.delivery == .waiting, claim(current) else {
                return nil
            }
            return Entry(sequence: entry.sequence, queued: MidgarQueuedEvent(event: entry.event, claim: current))
        }
        persistQueueNow()
    }

    private static func isCurrent(_ claim: MidgarSignalClaim?, in keys: MidgarSignalPeriodKeys) -> Bool {
        claim.map { keys.isCurrent($0.mark) } ?? true
    }

    /// What the next request carries. A new batch gets its number here and is written to disk with it before it leaves (``send(_:)``), so a run that ends without an answer sends the same batch again.
    private func nextBatch() -> Batch? {
        while let delivery = nextDelivery() {
            let entries = fitting(delivery)
            guard !entries.isEmpty else {
                continue
            }
            guard delivery == .waiting else {
                return Batch(delivery: delivery, entries: entries, isNew: false)
            }
            let numbered = MidgarQueuedEvent.Delivery.sent(batch: UUID().uuidString)
            let batch = Batch(delivery: numbered, entries: entries.map { $0.moved(to: numbered) }, isNew: true)
            replace(batch.entries)
            return batch
        }
        return nil
    }

    /// Which events go next: the ones never sent, or when there are none the batch that went unanswered the longest ago.
    private func nextDelivery() -> MidgarQueuedEvent.Delivery? {
        if queue.contains(where: { $0.queued.delivery == .waiting }) {
            return .waiting
        }
        return queue.map(\.queued.delivery).min { lastTries[$0, default: 0] < lastTries[$1, default: 0] }
    }

    /// The oldest events at one stage of their delivery that fit one request: at most the event limit and the byte limit. An event too large to ever fit is dropped here.
    private func fitting(_ delivery: MidgarQueuedEvent.Delivery) -> [Entry] {
        var batch: [Entry] = []
        var bytes = Self.bodyOverhead
        var oversized: Set<UInt64> = []
        for entry in queue where entry.queued.delivery == delivery {
            let size = Self.encodedSize(of: entry.event)
            if size + Self.bodyOverhead > policy.maximumBatchBytes {
                oversized.insert(entry.sequence)
                continue
            }
            let separator = batch.isEmpty ? 0 : 1
            guard batch.count < policy.maximumBatchEvents, bytes + separator + size <= policy.maximumBatchBytes else {
                break
            }
            batch.append(entry)
            bytes += separator + size
        }
        if !oversized.isEmpty {
            queue.removeAll { oversized.contains($0.sequence) }
            persistQueueNow()
        }
        return batch
    }

    /// Puts entries in the place of the ones they were made from. The queue is written with the next change.
    private func replace(_ entries: [Entry]) {
        let changed = Dictionary(uniqueKeysWithValues: entries.map { ($0.sequence, $0) })
        queue = queue.map { changed[$0.sequence] ?? $0 }
        queueIsDirty = true
    }

    /// `{"id":"` and a UUID, `","events":[` and `]}` around the comma-joined events.
    private static let bodyOverhead = 57

    private static func encodedSize(of event: MidgarSignalEvent) -> Int {
        (try? JSONEncoder().encode(event).count) ?? Int.max / 2
    }

    /// Sends one batch, once everything it says is on disk.
    private func send(_ batch: Batch) async -> Outcome {
        guard persistPending() else {
            return .unsent
        }
        tries += 1
        lastTries[batch.delivery] = tries
        var headers = ["X-Platform": platform]
        if let appVersion, !appVersion.isEmpty {
            headers["X-App-Version"] = appVersion
        }
        let request = MidgarRequest(
            service: "signals",
            path: "events",
            method: .post,
            headers: headers,
            body: MidgarSignalBatch(id: batch.delivery.number, events: batch.entries.map(\.event)),
            neverRetries: true
        )
        let sending = await client.deliver(request)
        guard case .failure(let error) = sending.result else {
            return .delivered
        }
        return outcome(for: error, mayHaveArrived: sending.mayHaveArrived)
    }

    /// Sends crash cards to `POST /v1/signals/diagnostics` under the rules of an event batch: nothing from anything but an App Store install, nothing while usage counts are off or killed, never an `Authorization` header. The fingerprint the server gave each card, in the order sent (nil for a card it dropped, and every one nil from a server that names none), when the cards are done with (taken, refused for good, or not to be sent at all); nil when they should be tried again later.
    func deliverCards(_ batch: MidgarCrashCardBatch) async -> [String?]? {
        let unnamed = [String?](repeating: nil, count: batch.cards.count)
        await resolveInstallSource()
        guard !isSuppressed else {
            return unnamed
        }
        let request = MidgarRequest(service: "signals", path: "diagnostics", method: .post, headers: describingHeaders, body: batch, neverRetries: true)
        do {
            let (data, _) = try await client.sendRaw(request)
            return MidgarCrashReplies.faults(in: data, count: batch.cards.count)
        } catch {
            return outcome(for: error).allowsNextBatch ? unnamed : nil
        }
    }

    /// Asks `GET /v1/signals/diagnostics/status` which of these reported faults are fixed: each fixed one's fingerprint with the version that fixes it, or nil when the question could not be answered now.
    func fetchFixes(_ fingerprints: [String]) async -> [String: String]? {
        let request = MidgarRequest(service: "signals", path: "diagnostics/status", method: .get, query: [URLQueryItem(name: "f", value: fingerprints.joined(separator: ","))], headers: describingHeaders, neverRetries: true)
        guard let (data, _) = try? await client.sendRaw(request) else {
            return nil
        }
        return MidgarCrashReplies.fixes(in: data)
    }

    /// The version of the app this instance reports, as sent in `X-App-Version`.
    nonisolated var currentAppVersion: String? {
        appVersion
    }

    /// `X-Platform`, and `X-App-Version` when the app has one.
    private var describingHeaders: [String: String] {
        var headers = ["X-Platform": platform]
        if let appVersion, !appVersion.isEmpty {
            headers["X-App-Version"] = appVersion
        }
        return headers
    }

    /// Offline, timeouts and server errors keep the events, a 429 keeps them and waits, and every other refusal means the batch can never be accepted.
    private func outcome(for error: MidgarHTTPError, mayHaveArrived: Bool = true) -> Outcome {
        switch error {
        case .rateLimited(let retryAfter, _):
            return .rateLimited(retryAfter: min(retryAfter ?? policy.defaultRetryAfter, policy.maximumRetryAfter))
        case .offline, .timeout, .cancelled, .tokenUnavailable, .decoding:
            return mayHaveArrived ? .unanswered : .unsent
        case .server(let status, let code, _):
            return (400..<500).contains(status) ? .dropped(status: status, code: code) : .unanswered
        case .unauthorized(let code):
            return .dropped(status: 401, code: code)
        case .paymentRequired(let code):
            return .dropped(status: 402, code: code)
        case .notFound(let code):
            return .dropped(status: 404, code: code)
        case .invalidRequest:
            return .dropped(status: 0, code: nil)
        }
    }

    /// Removes a delivered or refused batch from the queue, puts one that was certainly not counted back among the events never sent, or starts the `Retry-After` wait.
    private func settle(_ batch: Batch, _ outcome: Outcome) {
        failures = outcome.isFailure ? failures + 1 : 0
        switch outcome {
        case .delivered:
            remove(batch)
        case .dropped(let status, let code):
            remove(batch)
            logDropOnce(count: batch.entries.count, status: status, code: code)
        case .rateLimited(let retryAfter):
            blockedUntil = now().addingTimeInterval(retryAfter)
            takeBack(batch)
        case .unsent:
            takeBack(batch)
        case .unanswered:
            break
        }
    }

    private func remove(_ batch: Batch) {
        let sent = Set(batch.entries.map(\.sequence))
        queue.removeAll { sent.contains($0.sequence) }
        lastTries[batch.delivery] = nil
        persistQueueNow()
    }

    /// Returns a batch the server certainly did not count to the events waiting, so they go out with the ones that came since. One that was tried before stays as it is, because that try may have arrived.
    private func takeBack(_ batch: Batch) {
        guard batch.isNew else {
            return
        }
        lastTries[batch.delivery] = nil
        replace(batch.entries.map { $0.moved(to: .waiting) })
        persistPending()
    }

    private func logDropOnce(count: Int, status: Int, code: String?) {
        guard !hasLoggedDrop else {
            return
        }
        hasLoggedDrop = true
        logger("signals dropped \(count) events after HTTP \(status) \(code ?? "-"); later refusals are not logged")
    }

    /// Arms the timer for whatever is still queued: the spacing while a full batch is waiting and the regular interval otherwise, or, after a 429 or a failure, the wait it asks for in place of a timer armed before it that would come too soon.
    private func scheduleFollowUp(after outcome: Outcome) {
        guard !queue.isEmpty else {
            return
        }
        switch outcome {
        case .delivered, .dropped:
            scheduleTimer(after: queue.count >= policy.flushThreshold ? policy.minimumSpacing : policy.flushInterval)
        case .unanswered, .unsent, .rateLimited:
            cancelTimer()
            scheduleTimer(after: waitBeforeSending(explicit: false))
        }
    }

    private func cancelTimer() {
        timer?.cancel()
        timer = nil
        timerFireDate = nil
    }
}
