import Foundation
import Testing
@testable import MidgarCore

private let first = "0123456789abcdef"
private let second = "fedcba9876543210"

private func card(_ kind: MidgarCrashCard.Kind, version: String? = nil) -> MidgarCrashCard {
    MidgarCrashCard(kind: kind, frames: [MidgarCrashFrame(binary: "Flaccy", uuid: "5F8A2C1E-0B7D-4E11-9A3C-2D6F4B8E7A10", offset: 4_096, inApp: true)], version: version)
}

private func fault(_ fingerprint: String, _ kind: MidgarCrashReply.Fault = .crash, version: String? = "2.1", day: String = "2027-01-15", acknowledged: Bool = true, fixedIn: String? = nil) -> MidgarReportedFault {
    MidgarReportedFault(fingerprint: fingerprint, fault: kind, version: version, day: day, acknowledged: acknowledged, fixedIn: fixedIn)
}

@Suite struct CrashReplyRuleTests {
    @Test func aTakenCrashOrFreezeIsKeptOnceAndOtherFaultsAreNot() {
        let cards = [card(.crash), card(.hang), card(.cpu), card(.crash), card(.disk)]
        let faults: [String?] = [first, second, "1111111111111111", nil, "2222222222222222"]
        let kept = MidgarCrashReplies.noting(cards, faults: faults, version: "2.1", day: "2027-01-15", in: [])
        #expect(kept.map(\.fingerprint) == [first, second])
        #expect(kept.map(\.fault) == [.crash, .hang])
        #expect(kept.allSatisfy { $0.version == "2.1" && $0.day == "2027-01-15" && !$0.acknowledged && $0.fixedIn == nil })
        #expect(MidgarCrashReplies.noting([card(.crash)], faults: [first], version: "2.1", day: "2027-01-16", in: kept) == kept)
        #expect(MidgarCrashReplies.noting([card(.crash)], faults: ["not-a-fingerprint"], version: "2.2", day: "2027-01-16", in: []).isEmpty)
    }

    @Test func atMostEightAreKeptTheNewestAndNoneOlderThanNinetyDays() {
        let many = (0..<10).map { String(format: "%016x", $0) }
        let kept = MidgarCrashReplies.noting(many.map { _ in card(.crash) }, faults: many, version: "2.1", day: "2027-01-15", in: [])
        #expect(kept.map(\.fingerprint) == Array(many.suffix(8)))
        let aged = [fault(first, day: "2026-10-17"), fault(second, day: "2026-10-16")]
        #expect(MidgarCrashReplies.pruned(aged, today: "2027-01-15").map(\.fingerprint) == [first])
    }

    @Test func theFingerprintsOfAnAnswerAreReadOnlyWhenTheyLineUpWithTheCards() {
        #expect(MidgarCrashReplies.faults(in: Data(#"{"accepted":1,"dropped":1,"faults":[null,"0123456789abcdef"]}"#.utf8), count: 2) == [nil, first])
        #expect(MidgarCrashReplies.faults(in: Data(#"{"accepted":1,"dropped":0}"#.utf8), count: 1) == [nil])
        #expect(MidgarCrashReplies.faults(in: Data(#"{"faults":["0123456789abcdef"]}"#.utf8), count: 2) == [nil, nil])
        #expect(MidgarCrashReplies.fixes(in: Data(#"{"fixed":{"0123456789abcdef":"2.2","fedcba9876543210":"soon","x":"2.2"}}"#.utf8)) == [first: "2.2"])
        #expect(MidgarCrashReplies.fixes(in: Data("nope".utf8)) == nil)
    }

    @Test func aFixIsKeptUnlessTheFaultCameFromThatVersionOrALaterOne() {
        let reported = [fault(first, version: "2.1"), fault(second, version: "2.2.0"), fault("1111111111111111", version: nil)]
        let applied = MidgarCrashReplies.applying([first: "2.2", second: "2.2", "1111111111111111": "2.2"], to: reported)
        #expect(applied.map(\.fingerprint) == [first, "1111111111111111"])
        #expect(applied.allSatisfy { $0.fixedIn == "2.2" })
    }

    @Test func aCrashIsJudgedByTheVersionItHappenedInAndNotByTheOneThatSentIt() {
        let kept = MidgarCrashReplies.noting([card(.crash, version: "5.1.5"), card(.hang)], faults: [first, second], version: "5.1.6", day: "2027-01-15", in: [])
        #expect(kept.map(\.version) == ["5.1.5", "5.1.6"])

        let applied = MidgarCrashReplies.applying([first: "5.1.6", second: "5.1.6"], to: kept)
        #expect(applied.map(\.fingerprint) == [first])
        #expect(applied.first?.fixedIn == "5.1.6")
    }

    @Test func aFaultThatHappensAgainTakesTheNewerVersionAndLosesAFixThatDidNotHold() {
        let kept = [fault(first, version: "5.1.5", fixedIn: "5.1.6"), fault(second, version: "5.1.5", fixedIn: "5.1.8")]
        let cards = [card(.crash, version: "5.1.6"), card(.crash, version: "5.1.6")]
        let again = MidgarCrashReplies.noting(cards, faults: [first, second], version: "5.1.7", day: "2027-01-16", in: kept)
        #expect(again.map(\.version) == ["5.1.6", "5.1.6"])
        #expect(again.map(\.fixedIn) == [nil, "5.1.8"])
        #expect(MidgarCrashReplies.applying([first: "5.1.6"], to: again).map(\.fingerprint) == [second])

        let older = MidgarCrashReplies.noting([card(.crash, version: "5.1.4")], faults: [first], version: "5.1.7", day: "2027-01-16", in: kept)
        #expect(older == kept)
    }

    @Test func versionsCompareNumberByNumber() {
        #expect(MidgarCrashReplies.compare("2.10", "2.9.1") == .orderedDescending)
        #expect(MidgarCrashReplies.compare("2.2", "2.2.0") == .orderedSame)
        #expect(MidgarCrashReplies.compare("1.99", "2") == .orderedAscending)
    }

    @Test func receivedSpeaksForEveryUnacknowledgedFaultInTheWordsOfTheNewest() throws {
        let reported = [fault(first, .crash, acknowledged: false), fault(second, .hang, acknowledged: false), fault("1111111111111111", acknowledged: true)]
        let reply = try #require(MidgarCrashReplies.receivedReply(reported))
        #expect(reply.fault == .hang)
        #expect(reply.news == .received)
        #expect(reply.fingerprints == [first, second])
        let told = MidgarCrashReplies.told(reply, in: reported)
        #expect(told.allSatisfy { $0.acknowledged })
        #expect(MidgarCrashReplies.receivedReply(told) == nil)
    }

    @Test func theFixThisVersionCarriesComesFirstAndAToldFixLeavesTheList() throws {
        let reported = [fault(first, fixedIn: "2.4"), fault(second, .hang, fixedIn: "2.2"), fault("1111111111111111")]
        #expect(MidgarCrashReplies.fixedFault(reported, running: "2.3")?.fingerprint == second)
        #expect(MidgarCrashReplies.fixedFault(reported, running: "2.1")?.fingerprint == second)
        #expect(MidgarCrashReplies.fixedFault([reported[0]], running: "2.1")?.fingerprint == first)
        let reply = MidgarCrashReply(fault: .hang, news: .fixedHere(version: "2.2"), fingerprints: MidgarCrashReplies.fixedBy("2.2", in: reported))
        #expect(MidgarCrashReplies.told(reply, in: reported).map(\.fingerprint) == [first, "1111111111111111"])
    }

    @Test func aStateFileFromBeforeCrashRepliesStillReads() throws {
        let old = Data(#"{"day":"2027-01-15","taken":["ab"],"pending":[],"lastSent":"2027-01-14"}"#.utf8)
        let state = try JSONDecoder().decode(MidgarDiagnosticsState.self, from: old)
        #expect(state.taken == ["ab"])
        #expect(state.lastSent == "2027-01-14")
        #expect(state.reported.isEmpty)
        #expect(state.fixesAsked == nil)
    }

    @Test func theAppStoreListingIsTheFirstResultsVersionAndHttpsPage() {
        let answer = Data(#"{"resultCount":1,"results":[{"version":"2.2.0","trackViewUrl":"https://apps.apple.com/fi/app/flaccy/id6787493695?uo=4"}]}"#.utf8)
        #expect(MidgarAppStoreLookup.listing(in: answer) == MidgarAppStoreLookup.Listing(version: "2.2.0", page: URL(string: "https://apps.apple.com/fi/app/flaccy/id6787493695?uo=4")!))
        #expect(MidgarAppStoreLookup.listing(in: Data(#"{"resultCount":0,"results":[]}"#.utf8)) == nil)
        #expect(MidgarAppStoreLookup.listing(in: Data(#"{"results":[{"version":"2.2","trackViewUrl":"http://example.com"}]}"#.utf8)) == nil)
    }
}

/// Records the replies shown and answers whether each was seen.
private final class ReplyRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var shown: [MidgarCrashReply] = []
    private var seen = true

    var replies: [MidgarCrashReply] {
        lock.withLock { shown }
    }

    func setSeen(_ value: Bool) {
        lock.withLock { seen = value }
    }

    var present: MidgarCrashReplyPresenter.Present {
        { [self] reply in
            lock.withLock {
                shown.append(reply)
                return seen
            }
        }
    }
}

/// Counts the App Store lookups and answers with a fixed listing.
private final class StoreStub: @unchecked Sendable {
    private let lock = NSLock()
    private var asked = 0
    private let listing: MidgarAppStoreLookup.Listing?

    init(version: String?) {
        listing = version.map { MidgarAppStoreLookup.Listing(version: $0, page: URL(string: "https://apps.apple.com/app/id6787493695")!) }
    }

    var count: Int {
        lock.withLock { asked }
    }

    var lookup: MidgarAppStoreLookup {
        MidgarAppStoreLookup { [self] in
            lock.withLock {
                asked += 1
                return listing
            }
        }
    }
}

/// The signals of a test, for a stub that is made before them and answers with something the person does meanwhile.
private final class RunningSignals: @unchecked Sendable {
    private let lock = NSLock()
    private var signals: MidgarSignals?

    func run(_ signals: MidgarSignals) {
        lock.withLock { self.signals = signals }
    }

    func turnOff() async {
        let running = lock.withLock { signals }
        running?.setEnabled(false)
        await running?.applyConsent()
    }
}

@Suite struct CrashReplyFlowTests {
    private func statusRequests(_ harness: SignalsHarness) -> [CapturedRequest] {
        harness.host.requests.filter { $0.url.path.hasSuffix("/signals/diagnostics/status") }
    }

    private func seedReported(_ harness: SignalsHarness, _ faults: [MidgarReportedFault]) {
        let store = MidgarDiagnosticsStore(fileURL: MidgarSignalsStore(directory: harness.directory, appID: harness.appID).sibling("diagnostics"))
        var state = store.load()
        state.reported = faults
        store.save(state)
    }

    private func reported(_ harness: SignalsHarness) -> [MidgarReportedFault] {
        MidgarDiagnosticsStore(fileURL: MidgarSignalsStore(directory: harness.directory, appID: harness.appID).sibling("diagnostics")).load().reported
    }

    @Test func aTakenCrashIsToldOnceThenNothingIsAskedTheSameDay() async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let recorder = ReplyRecorder()
        let signals = harness.makeSignals(crashReplyPresenter: recorder.present)
        let card = card(.crash)
        MidgarDiagnosticsStore(fileURL: MidgarSignalsStore(directory: harness.directory, appID: harness.appID).sibling("diagnostics")).save(MidgarDiagnosticsState(day: "", taken: [], pending: [card]))
        harness.host.enqueue([.json(202, #"{"accepted":1,"dropped":0,"faults":["0123456789abcdef"]}"#), .json(200, #"{"fixed":{}}"#)])

        await signals.sendPendingCards()
        await signals.offerCrashReply()
        await signals.offerCrashReply()
        await signals.offerCrashReply()

        #expect(recorder.replies.map(\.news) == [.received])
        #expect(recorder.replies.first?.fault == .crash)
        #expect(reported(harness).map(\.acknowledged) == [true])
        #expect(statusRequests(harness).count == 1)
        let asked = try #require(statusRequests(harness).first)
        #expect(asked.method == "GET")
        #expect(asked.url.query == "f=0123456789abcdef")
        #expect(asked.headers["Authorization"] == nil)
        #expect(asked.headers["X-App-Version"] == "2.1")
    }

    @Test func aCrashSentAfterAQuietCheckIsStillTold() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let recorder = ReplyRecorder()
        let signals = harness.makeSignals(crashReplyPresenter: recorder.present)
        await signals.offerCrashReply()
        #expect(recorder.replies.isEmpty)

        MidgarDiagnosticsStore(fileURL: MidgarSignalsStore(directory: harness.directory, appID: harness.appID).sibling("diagnostics")).save(MidgarDiagnosticsState(day: "", taken: [], pending: [card(.hang)]))
        harness.host.enqueue([.json(202, #"{"accepted":1,"dropped":0,"faults":["0123456789abcdef"]}"#)])
        await signals.sendPendingCards()
        await signals.offerCrashReply()

        #expect(recorder.replies.map(\.news) == [.received])
        #expect(recorder.replies.first?.fault == .hang)
    }

    @Test func aReplyThatWasNotSeenIsOfferedAgain() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let recorder = ReplyRecorder()
        recorder.setSeen(false)
        seedReported(harness, [fault(first, acknowledged: false)])
        let signals = harness.makeSignals(crashReplyPresenter: recorder.present)

        await signals.offerCrashReply()
        recorder.setSeen(true)
        await signals.offerCrashReply()
        await signals.offerCrashReply()

        #expect(recorder.replies.map(\.news) == [.received, .received])
    }

    @Test func aFixThisVersionCarriesIsToldOnceAndTheFaultLeaves() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let recorder = ReplyRecorder()
        seedReported(harness, [fault(first, version: "2.0")])
        harness.host.enqueue([.json(200, #"{"fixed":{"0123456789abcdef":"2.1"}}"#)])
        let store = StoreStub(version: "2.1")
        let signals = harness.makeSignals(appVersion: "2.1", appStore: store.lookup, crashReplyPresenter: recorder.present)

        await signals.offerCrashReply()
        await signals.offerCrashReply()

        #expect(recorder.replies.map(\.news) == [.fixedHere(version: "2.1")])
        #expect(reported(harness).isEmpty)
        #expect(store.count == 0)
    }

    @Test func aFixInAnUpdateIsToldOnlyOnceTheAppStoreOffersItAskingOnceADay() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let recorder = ReplyRecorder()
        seedReported(harness, [fault(first, version: "2.1")])
        harness.host.enqueue([.json(200, #"{"fixed":{"0123456789abcdef":"2.2"}}"#)])
        let notYet = StoreStub(version: "2.1")
        let signals = harness.makeSignals(appVersion: "2.1", appStore: notYet.lookup, crashReplyPresenter: recorder.present)

        await signals.offerCrashReply()
        await signals.offerCrashReply()
        #expect(recorder.replies.isEmpty)
        #expect(notYet.count == 1)
        #expect(reported(harness).first?.fixedIn == "2.2")

        harness.clock.advance(by: 86_400)
        let live = StoreStub(version: "2.2.0")
        let nextDay = harness.makeSignals(appVersion: "2.1", appStore: live.lookup, crashReplyPresenter: recorder.present)
        await nextDay.offerCrashReply()

        #expect(recorder.replies.map(\.news) == [.fixedInUpdate(version: "2.2", storeURL: URL(string: "https://apps.apple.com/app/id6787493695")!)])
        #expect(statusRequests(harness).count == 1)
        #expect(reported(harness).isEmpty)
    }

    @Test func countsTurnedOffWhileTheAppStoreIsAskedShowNothingAndKeepNothing() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let recorder = ReplyRecorder()
        seedReported(harness, [fault(first, version: "2.1")])
        harness.host.enqueue([.json(200, #"{"fixed":{"0123456789abcdef":"2.2"}}"#)])
        let running = RunningSignals()
        let lookup = MidgarAppStoreLookup {
            await running.turnOff()
            return MidgarAppStoreLookup.Listing(version: "2.2", page: URL(string: "https://apps.apple.com/app/id6787493695")!)
        }
        let signals = harness.makeSignals(appVersion: "2.1", appStore: lookup, crashReplyPresenter: recorder.present)
        running.run(signals)

        await signals.offerCrashReply()

        #expect(statusRequests(harness).count == 1)
        #expect(recorder.replies.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: signals.diagnosticsStore.fileURL.path))
    }

    @Test func aFaultReportedFromTheFixingVersionIsNeverCalledFixed() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let recorder = ReplyRecorder()
        seedReported(harness, [fault(first, version: "2.2")])
        harness.host.enqueue([.json(200, #"{"fixed":{"0123456789abcdef":"2.2"}}"#)])
        let signals = harness.makeSignals(appVersion: "2.2", crashReplyPresenter: recorder.present)

        await signals.offerCrashReply()

        #expect(recorder.replies.isEmpty)
        #expect(reported(harness).isEmpty)
    }

    @Test func nothingIsAskedOrShownWithoutReportsAPresenterUsageCountsOrAStoreInstall() async {
        let quiet = SignalsHarness()
        defer { quiet.cleanUp() }
        let recorder = ReplyRecorder()
        await quiet.makeSignals(crashReplyPresenter: recorder.present).offerCrashReply()
        #expect(quiet.host.requests.isEmpty)

        let unpresented = SignalsHarness()
        defer { unpresented.cleanUp() }
        seedReported(unpresented, [fault(first)])
        await unpresented.makeSignals().offerCrashReply()
        #expect(unpresented.host.requests.isEmpty)
        #expect(reported(unpresented).count == 1)

        let off = SignalsHarness()
        defer { off.cleanUp() }
        seedReported(off, [fault(first, acknowledged: false)])
        let silenced = off.makeSignals(crashReplyPresenter: recorder.present)
        silenced.setEnabled(false)
        await silenced.offerCrashReply()

        let test = SignalsHarness()
        defer { test.cleanUp() }
        seedReported(test, [fault(first, acknowledged: false)])
        await test.makeSignals(isTestInstall: { true }, crashReplyPresenter: recorder.present).offerCrashReply()

        #expect(recorder.replies.isEmpty)
        #expect(off.host.requests.isEmpty)
        #expect(test.host.requests.isEmpty)
    }

    @Test func aQuestionThatFailsLosesNothingThatWasSentWhileItWasOut() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        seedReported(harness, [fault(first, version: "2.1", fixedIn: "2.2"), fault(second, version: "2.1")])
        harness.host.enqueue([.json(503, "{}").delayed(by: 0.3), .failing(.timedOut)])
        let signals = harness.makeSignals(appVersion: "2.1", crashReplyPresenter: ReplyRecorder().present)

        let asking = Task { await signals.offerCrashReply() }
        #expect(await eventually { statusRequests(harness).count == 1 })
        await signals.changeDiagnostics { $0.pending = [card(.crash)] }
        await signals.sendPendingCards()
        await asking.value

        let kept = signals.diagnosticsStore.load()
        #expect(kept.sent.map(\.cards) == [[card(.crash)]])
        #expect(kept.storeAsked == MidgarSignals.dayKey(harness.clock.now))
        #expect(kept.reported.map(\.fingerprint) == [first, second])
    }

    @Test func aFailedQuestionIsAskedAgainOnTheNextOffer() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let recorder = ReplyRecorder()
        seedReported(harness, [fault(first, version: "2.0")])
        harness.host.enqueue([.json(503, "{}"), .json(200, #"{"fixed":{"0123456789abcdef":"2.1"}}"#)])
        let signals = harness.makeSignals(appVersion: "2.1", crashReplyPresenter: recorder.present)

        await signals.offerCrashReply()
        await signals.offerCrashReply()

        #expect(statusRequests(harness).count == 2)
        #expect(recorder.replies.map(\.news) == [.fixedHere(version: "2.1")])
    }
}
