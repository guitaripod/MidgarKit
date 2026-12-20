import Foundation

/// The body of `POST /v1/signals/diagnostics`.
struct MidgarCrashCardBatch: Encodable, Sendable {
    let cards: [MidgarCrashCard]
}

/// The crash cards waiting to be sent, the faults already taken today, and the crashes and freezes the server took, which the app tells the person about.
struct MidgarDiagnosticsState: Codable, Sendable, Equatable {
    var day = ""
    var taken: [String] = []
    var pending: [MidgarCrashCard] = []
    /// The UTC day the last crash card left, for the screen that tells the person what the app sends.
    var lastSent: String?
    var reported: [MidgarReportedFault] = []
    /// The UTC day the server was last asked which reported faults are fixed.
    var fixesAsked: String?
    /// The UTC day the App Store was last asked whether a fixing version is out.
    var storeAsked: String?
}

extension MidgarDiagnosticsState {
    /// Reads a file of any MidgarKit version: one written before crash replies has no `reported` and no asked days.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        day = try container.decodeIfPresent(String.self, forKey: .day) ?? ""
        taken = try container.decodeIfPresent([String].self, forKey: .taken) ?? []
        pending = try container.decodeIfPresent([MidgarCrashCard].self, forKey: .pending) ?? []
        lastSent = try container.decodeIfPresent(String.self, forKey: .lastSent)
        reported = try container.decodeIfPresent([MidgarReportedFault].self, forKey: .reported) ?? []
        fixesAsked = try container.decodeIfPresent(String.self, forKey: .fixesAsked)
        storeAsked = try container.decodeIfPresent(String.self, forKey: .storeAsked)
    }
}

/// `<directory>/signals-diagnostics-<app>.json`, next to the event queue, so a card made while offline goes out after the next launch.
struct MidgarDiagnosticsStore: Sendable {
    let fileURL: URL

    func load() -> MidgarDiagnosticsState {
        guard let data = try? Data(contentsOf: fileURL), let state = try? JSONDecoder().decode(MidgarDiagnosticsState.self, from: data) else {
            return MidgarDiagnosticsState()
        }
        return state
    }

    /// Replaces the file, or removes it when nothing is worth keeping.
    func save(_ state: MidgarDiagnosticsState) {
        guard state != MidgarDiagnosticsState() else {
            try? FileManager.default.removeItem(at: fileURL)
            return
        }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(state).write(to: fileURL, options: .atomic)
    }
}

extension MidgarSignals {
    /// The most cards one install sends in a day, so an app that crashes in a loop reports the loop once.
    static let dailyCardLimit = 5
    static let cardsPerRequest = 5

    nonisolated var diagnosticsStore: MidgarDiagnosticsStore {
        MidgarDiagnosticsStore(fileURL: store.sibling("diagnostics"))
    }

    /// Turns the JSON of one MetricKit diagnostic payload into crash cards and sends them. A fault already taken today is not taken again, at most five are taken in a day, and what cannot be sent now waits on disk for the next launch. While usage counts are off, killed, or this is not an App Store install, nothing is kept and nothing is sent.
    ///
    /// - Parameters:
    ///   - data: `MXDiagnosticPayload.jsonRepresentation()`.
    ///   - appBinaries: The names of the binaries that ship inside the app.
    ///   - trail: The trail of the run before this launch.
    ///   - thrown: Where the uncaught exception that ended an earlier run was thrown. Once a card has taken it, its file is removed.
    /// - Returns: Whether a card took `thrown`, so the next payload of the same delivery is not given it again.
    @discardableResult
    func recordDiagnosticJSON(_ data: Data, appBinaries: Set<String>, trail: MidgarTrailSnapshot?, thrown: MidgarThrowSnapshot? = nil) async -> Bool {
        let cards = MidgarCrashCards.cards(fromDiagnosticJSON: data, appBinaries: appBinaries, trail: trail, thrown: thrown)
        guard !cards.isEmpty else {
            return false
        }
        let tookThrow = thrown.map { thrown in cards.contains { $0.frames == MidgarCrashCards.kept(thrown.frames) } } ?? false
        if tookThrow {
            MidgarThrow.forget()
        }
        await resolveInstallSource()
        guard !isSuppressed else {
            diagnosticsStore.save(MidgarDiagnosticsState())
            MidgarThrow.forget()
            return tookThrow
        }
        var state = diagnosticsStore.load()
        let today = Self.dayKey(now())
        if state.day != today {
            state.day = today
            state.taken = []
        }
        for card in cards {
            let key = Self.stableHash(card.key)
            guard state.taken.count < Self.dailyCardLimit, !state.taken.contains(key) else {
                continue
            }
            state.taken.append(key)
            state.pending.append(card)
        }
        diagnosticsStore.save(state)
        await sendPendingCards()
        Task { await offerCrashReply() }
        return tookThrow
    }

    /// Sends the cards that wait on disk, five to a request, and forgets the ones the server took or refused for good. A request that could not be made leaves the rest for the next launch.
    func sendPendingCards() async {
        var state = diagnosticsStore.load()
        guard !state.pending.isEmpty else {
            return
        }
        await resolveInstallSource()
        guard !isSuppressed else {
            diagnosticsStore.save(MidgarDiagnosticsState())
            return
        }
        while !state.pending.isEmpty {
            let batch = Array(state.pending.prefix(Self.cardsPerRequest))
            guard let delivery = await deliverCards(batch) else {
                break
            }
            state.pending.removeFirst(batch.count)
            state.lastSent = Self.dayKey(now())
            state.reported = MidgarCrashReplies.noting(batch, faults: delivery, version: currentAppVersion, day: Self.dayKey(now()), in: state.reported)
            hasNoCrashReports = hasNoCrashReports && state.reported.isEmpty
            diagnosticsStore.save(isSuppressed ? MidgarDiagnosticsState() : state)
        }
    }

    /// Whether this app adopted Lifestream 3: its registry entry has a `[lifestream]` table, which is what limits the newer events to it. An app that has not sends what it sent before and nothing else: no crash card, no MetricKit figure, no tier, no story and no experiment.
    nonisolated var hasAdopted: Bool {
        allows("health.crashed")
    }

    /// Whether this app sends a crash card when it crashes or freezes: it adopted Lifestream 3 and usage counts are on. The Usage Counts screen says so.
    public nonisolated var sendsCrashReports: Bool {
        hasAdopted && consent.isEnabled
    }

    /// The UTC day (`YYYY-MM-DD`) the last crash card left this install, or nil when none has.
    public nonisolated var lastCrashReportDay: String? {
        diagnosticsStore.load().lastSent
    }

    /// ``sendsCrashReports`` of the ``shared`` instance; false until signals are configured.
    public nonisolated static var sendsCrashReports: Bool {
        shared?.sendsCrashReports ?? false
    }

    /// ``lastCrashReportDay`` of the ``shared`` instance.
    public nonisolated static var lastCrashReportDay: String? {
        shared?.lastCrashReportDay
    }

    /// Whether the registry lets this app send the event of that name. An event the registry does not know is for the server to refuse.
    nonisolated func allows(_ name: String) -> Bool {
        MidgarSignalCatalog.entry(named: name)?.isAllowed(for: appID) ?? true
    }

    /// What an app's launch does for diagnostics: answers where the install came from, sends the cards an earlier run could not, and on the platforms that have MetricKit subscribes to it, so crashes, freezes and the day's launch and memory figures arrive without the app asking. It also stamps the crash trail with this run's start and, while usage counts are on, keeps where an uncaught exception is thrown. Does nothing outside an app's own process.
    func startDiagnostics() async {
        guard MidgarSignalsPlatform.isApp(), hasAdopted else {
            return
        }
        MidgarTrail.beginRun()
        if consent.isEnabled {
            MidgarThrow.install(appBinaries: MidgarSignalsPlatform.bundleBinaries())
        } else {
            MidgarThrow.forget()
        }
        await resolveInstallSource()
        await sendPendingCards()
        #if canImport(MetricKit) && (os(iOS) || os(macOS))
        startCollectingMetrics()
        #endif
        await offerCrashReply()
    }

    /// The UTC calendar day of a moment, `YYYY-MM-DD`.
    static func dayKey(_ moment: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let parts = calendar.dateComponents([.year, .month, .day], from: moment)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// A short hash of a card's key that is the same in every launch (Swift's own hashing is seeded per process): FNV-1a over its bytes, in hex.
    static func stableHash(_ text: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
        }
        return String(hash, radix: 16)
    }
}
