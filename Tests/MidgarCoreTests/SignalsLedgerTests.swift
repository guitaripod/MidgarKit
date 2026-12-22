import Foundation
import Testing
@testable import MidgarCore

@Suite struct SignalsLedgerTests {
    @Test func theLedgerSurvivesARelaunch() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let first = harness.makeSignals()
        await first.send(.funnelStep(step: .samplePlayed))
        await first.noteActive()
        _ = await harness.drain(first)

        let relaunched = harness.makeSignals()
        await relaunched.send(.funnelStep(step: .samplePlayed))
        await relaunched.noteActive()
        await relaunched.send(.funnelStep(step: .libraryFilled))

        #expect(await relaunched.pendingCount == 1)
    }

    @Test func entriesOfPassedPeriodsArePrunedOnTheNextWriteAndLifetimeEntriesStay() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals()
        harness.align(to: .month)
        await signals.send(.funnelStep(step: .samplePlayed))
        await signals.noteActive()
        await signals.deliver(name: "d", props: [:], uniqueness: .daily, carriesCohort: false)
        await signals.persistPending()
        #expect(harness.ledgerOnDisk.count == 5)

        harness.advance(toNext: .month)
        await signals.deliver(name: "d", props: [:], uniqueness: .daily, carriesCohort: false)
        await signals.persistPending()

        let marks = harness.ledgerOnDisk
        let keys = MidgarSignalPeriodKeys(at: harness.clock.now)
        #expect(marks == [
            "funnel.step|step=sample_played": "lifetime",
            "d": keys.day,
        ])
    }

    @Test func sendingDoesNotWriteToDiskPerCallAndTheLedgerFollowsOnFlush() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals(policy: .standard.waitingForAFlush)

        for step in MidgarSignal.FunnelStep.allCases { await signals.send(.funnelStep(step: step)) }
        await signals.send(.paywallView(placement: .paywall))

        #expect(await signals.writeCount == 0)
        #expect(!harness.ledgerFileExists)
        #expect(!harness.queueFileExists)

        await signals.persistPending()
        #expect(await signals.writeCount == 3, "the queue, the ledger and the context that counted the purchase screen")
        #expect(harness.ledgerOnDisk.count == MidgarSignal.FunnelStep.allCases.count + 1, "every first-run step and the day the purchase screen was counted")
        #expect(harness.queueFileExists)
    }

    @Test func theLedgerIsWrittenOnItsOwnAfterTheWriteDelay() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals(policy: .standard.persisting(after: 0.05))

        await signals.send(.funnelStep(step: .samplePlayed))
        await signals.send(.funnelStep(step: .libraryFilled))

        #expect(await eventually { harness.ledgerOnDisk.count == 2 })
        #expect(await signals.writeCount == 2)
    }

    @Test func manyChangesInsideTheDelayAreOneWrite() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals(policy: .standard.waitingForAFlush.persisting(after: 0.2))

        for index in 0..<50 { await signals.deliver(name: "d", props: ["n": .int(index)], uniqueness: .daily, carriesCohort: false) }

        #expect(await eventually { harness.ledgerFileExists })
        #expect(await signals.writeCount == 2)
    }

    @Test func aLedgerThatCannotBeReadStartsEmpty() async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        try FileManager.default.createDirectory(at: harness.directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: harness.ledgerFile)
        let signals = harness.makeSignals()

        await signals.send(.funnelStep(step: .samplePlayed))

        #expect(await signals.pendingCount == 1)
    }

    @Test func theLedgerStopsRememberingPastItsCapacityButStillSends() {
        func forLife(_ key: String) -> MidgarSignalClaim {
            MidgarSignalClaim(key: key, mark: MidgarSignalsLedger.lifetimeMark)
        }
        var ledger = MidgarSignalsLedger()
        var allNew = true
        for index in 0..<MidgarSignalsLedger.capacity {
            allNew = ledger.claim(forLife("k\(index)")) && allNew
        }
        let overflowFirst = ledger.claim(forLife("overflow"))
        let overflowAgain = ledger.claim(forLife("overflow"))
        let known = ledger.claim(forLife("k0"))

        #expect(allNew)
        #expect(overflowFirst)
        #expect(overflowAgain)
        #expect(ledger.marks.count == MidgarSignalsLedger.capacity)
        #expect(!known)
    }

    @Test func keysNameTheEventAndItsPropsInOrder() {
        #expect(MidgarSignalsLedger.key(name: "tap", props: [:]) == "tap")
        #expect(MidgarSignalsLedger.key(name: "tap", props: ["b": 2, "a": "x", "c": true]) == "tap|a=x|b=2|c=true")
    }
}
