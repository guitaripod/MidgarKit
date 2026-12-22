import Foundation
import Testing
@testable import MidgarCore

@Suite struct SignalsBatchNumberTests {
    private static let answerLost = StubReply.failing(.timedOut)
    private static let offline = StubReply.failing(.notConnectedToInternet)
    private static let busy = StubReply.json(429, "{}", headers: ["Retry-After": "5"])

    private func indices(_ harness: SignalsHarness) -> [[Int]] {
        harness.sentBatches.map { $0.compactMap { ($0["props"] as? [String: Int])?["n"] } }
    }

    private func numbers(_ harness: SignalsHarness) throws -> [String] {
        try harness.batchNumbers.map { try #require($0) }
    }

    @Test func aBatchWhoseAnswerIsLostGoesOutAgainWithItsNumberAndItsEvents() async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue([Self.answerLost, .json(503, "{}"), acceptedReply])
        let signals = harness.makeSignals()
        await recordTaps(signals, 0..<3)

        await signals.flush()
        await signals.flush()
        await signals.flush()

        #expect(indices(harness) == [[0, 1, 2], [0, 1, 2], [0, 1, 2]])
        #expect(Set(try numbers(harness)).count == 1)
        #expect(await signals.pendingCount == 0)
        #expect(!harness.queueFileExists)
    }

    @Test func aRunThatEndsWhileTheRequestIsOutLeavesItsNumberToTheNext() async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue([Self.answerLost.delayed(by: 0.4), acceptedReply])
        let first = harness.makeSignals()
        await recordTaps(first, 0..<2)
        let leaving = Task { await first.flush() }
        #expect(await eventually { harness.host.requests.count == 1 })
        let onDisk = harness.store.load()

        let relaunched = harness.makeSignals()
        await leaving.value
        await relaunched.flush()

        let sent = try numbers(harness)
        #expect(onDisk.map(\.delivery) == Array(repeating: .sent(batch: sent[0]), count: 2))
        #expect(sent == [sent[0], sent[0]])
        #expect(indices(harness) == [[0, 1], [0, 1]])
        #expect(await relaunched.pendingCount == 0)
    }

    @Test func nothingLeavesUntilTheDiskKeepsItsNumberAndWhatWasSaid() async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.answer { _ in acceptedReply }
        let signals = harness.makeSignals()
        try harness.disk(refuses: true)
        await signals.noteActive()
        await signals.flush()
        await signals.flush()
        #expect(harness.host.requests.isEmpty)
        #expect(await signals.pendingCount == 3)
        #expect(await harness.gate.durations.suffix(2) == [60, 120])

        try harness.disk(refuses: false)
        await signals.flush()
        #expect(harness.sentBatches.map(\.count) == [3])
        #expect(harness.ledgerOnDisk.count == 3)
        #expect(await signals.pendingCount == 0)
    }

    @Test func everyBatchHasANumberOfItsOwn() async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue(Array(repeating: acceptedReply, count: 3))
        let signals = harness.makeSignals()
        await recordTaps(signals, 0..<1)
        await signals.flush()
        harness.seed((0..<60).map { (name: "tap", props: ["n": .int($0)]) })
        await harness.makeSignals().flush()

        let sent = try numbers(harness)
        #expect(sent.count == 3)
        #expect(Set(sent).count == 3)
        #expect(sent.allSatisfy { UUID(uuidString: $0) != nil })
    }

    @Test func newEventsNeverWaitBehindABatchWhoseAnswersGetLost() async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue([Self.answerLost, Self.answerLost, Self.answerLost, Self.answerLost, Self.answerLost])
        let signals = harness.makeSignals()

        for index in 0..<3 {
            await recordTaps(signals, index..<index + 1)
            await signals.flush()
        }
        await signals.flush()
        await signals.flush()

        #expect(indices(harness) == [[0], [1], [2], [0], [1]])
        let sent = try numbers(harness)
        #expect(sent[3] == sent[0])
        #expect(sent[4] == sent[1])
        #expect(Set(sent).count == 3)

        harness.host.enqueue([acceptedReply, acceptedReply, acceptedReply])
        await signals.flush()
        #expect(indices(harness).suffix(3) == [[2], [0], [1]])
        #expect(await signals.pendingCount == 0)
    }

    @Test func whatNeverLeftTheDeviceGoesOutWithTheEventsThatCameSince() async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue([Self.offline, Self.offline, acceptedReply])
        let signals = harness.makeSignals()
        await recordTaps(signals, 0..<2)
        await signals.flush()
        #expect(harness.store.load().map(\.delivery) == [.waiting, .waiting])
        await recordTaps(signals, 2..<3)
        await signals.flush()
        await recordTaps(signals, 3..<4)
        await signals.flush()

        #expect(indices(harness) == [[0, 1], [0, 1, 2], [0, 1, 2, 3]])
        #expect(await signals.pendingCount == 0)
    }

    @Test func aBatchThatMayHaveArrivedKeepsItsNumberThroughARefusalAndAnHourWithoutANetwork() async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue([Self.answerLost, Self.offline, Self.busy, acceptedReply])
        let signals = harness.makeSignals()
        await recordTaps(signals, 0..<2)
        for _ in 0..<3 {
            await signals.flush()
        }
        harness.clock.advance(by: 6)
        await signals.flush()

        #expect(indices(harness) == [[0, 1], [0, 1], [0, 1], [0, 1]])
        #expect(Set(try numbers(harness)).count == 1)
        #expect(await signals.pendingCount == 0)
    }

    @Test func aBatchTheServerWasTooBusyForWasNotCountedSoItIsJoinedByNewEvents() async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue([Self.busy, acceptedReply])
        let signals = harness.makeSignals()
        await recordTaps(signals, 0..<1)
        await signals.flush()
        await recordTaps(signals, 1..<2)
        harness.clock.advance(by: 6)
        await signals.flush()

        #expect(indices(harness) == [[0], [0, 1]])
        #expect(await signals.pendingCount == 0)
    }

    @Test func aQueueAnOlderMidgarKitLeftGoesOutInItsOrderWithoutANumberUntilItIsAnswered() async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        try FileManager.default.createDirectory(at: harness.directory, withIntermediateDirectories: true)
        try Data(#"[{"name":"tap","props":{"n":0}},{"name":"tap","props":{"n":1},"claim":{"key":"tap","mark":"2027-W02"}}]"#.utf8).write(to: harness.store.fileURL)
        harness.host.enqueue([acceptedReply, Self.answerLost, Self.answerLost, acceptedReply])
        let signals = harness.makeSignals()
        await recordTaps(signals, 2..<3)

        await signals.flush()
        await signals.persistPending()
        #expect(harness.store.load().map(\.delivery) == [.unnumbered, .unnumbered])
        await harness.makeSignals().flush()
        await signals.flush()

        #expect(indices(harness) == [[2], [0, 1], [0, 1], [0, 1]])
        #expect(harness.batchNumbers.map { $0 == nil } == [false, true, true, true])
        #expect(await signals.pendingCount == 0)
    }

    @Test func aFullBatchFillsThe32KilobytesAndNeverPassesThem() async throws {
        for width in [9, 23, 40, 57, 64] {
            let harness = SignalsHarness()
            defer { harness.cleanUp() }
            let props = Dictionary(uniqueKeysWithValues: (0..<12).map { ("k\($0)", MidgarSignalValue.string(String(repeating: "x", count: width))) })
            harness.seed((0..<49).map { _ in (name: String(repeating: "n", count: width), props: props) })
            harness.host.answer { _ in acceptedReply }
            let limit = 9_000
            let signals = harness.makeSignals(policy: .standard.carrying(atMost: limit))

            await signals.flush()

            let one = try JSONEncoder().encode(try #require(MidgarSignalEvent(name: String(repeating: "n", count: width), props: props))).count
            let sizes = harness.host.requests.compactMap(\.body?.count)
            #expect(sizes.allSatisfy { $0 <= limit })
            #expect(sizes.dropLast().allSatisfy { $0 + 1 + one > limit })
            #expect(harness.sentBatches.map(\.count).reduce(0, +) == 49)
        }
    }

    @Test func eventsAreReadBackAtTheStageTheyWereSavedAt() throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let event = try #require(MidgarSignalEvent(name: "tap", props: ["batch": "a prop of that name stays a prop"]))
        let stages: [MidgarQueuedEvent.Delivery] = [.waiting, .sent(batch: "B1"), .unnumbered]
        let events = stages.map { MidgarQueuedEvent(event: event, claim: MidgarSignalClaim(key: "k", mark: "2027-W02"), delivery: $0) }

        harness.store.save(events)

        #expect(harness.store.load() == events)
    }
}
