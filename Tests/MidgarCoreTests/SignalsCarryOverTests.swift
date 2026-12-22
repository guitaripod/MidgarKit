import Foundation
import Testing
@testable import MidgarCore

@Suite struct SignalsCarryOverTests {
    private func periods(_ sent: [(name: String, props: [String: Any])]) -> [String] {
        sent.compactMap { $0.props["period"] as? String }.sorted()
    }

    /// Queues what the test asks for with no network, so it is still there when the clock moves on.
    private func offline(_ harness: SignalsHarness, _ signals: MidgarSignals) async {
        harness.host.enqueue([.failing(.notConnectedToInternet)])
        await signals.flush()
    }

    @Test func aDayThatCouldNotBeReportedIsNotASecondOneForTheDayItArrives() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals()
        harness.align(to: .weekOfYear)
        await signals.noteActive()
        await offline(harness, signals)
        #expect(await signals.pendingCount == 3)

        harness.clock.advance(by: 3_600 * 24)
        await signals.noteActive()
        #expect(await signals.pendingCount == 4)

        #expect(periods(await harness.drain(signals)) == ["day", "month", "week"])
        #expect(await signals.pendingCount == 0)
    }

    @Test func theSameHoldsForAnotherRunOfTheApp() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let first = harness.makeSignals()
        harness.align(to: .month)
        await first.noteActive()
        await offline(harness, first)

        harness.advance(toNext: .month)
        let relaunched = harness.makeSignals()
        #expect(await relaunched.pendingCount == 3)
        await relaunched.noteActive()

        #expect(periods(await harness.drain(relaunched)) == ["day", "month", "week"])
    }

    @Test func anEventTheNewPeriodDoesNotHaveYetCountsThereOnceAndNotAgain() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let first = harness.makeSignals()
        harness.align(to: .day)
        await first.deliver(name: "d", props: ["k": "a"], uniqueness: .daily, carriesCohort: false)
        await offline(harness, first)
        harness.advance(toNext: .day)
        await first.deliver(name: "d", props: ["k": "b"], uniqueness: .daily, carriesCohort: false)
        await offline(harness, first)

        harness.advance(toNext: .day)
        let relaunched = harness.makeSignals()
        #expect(await harness.drain(relaunched).compactMap { $0.props["k"] as? String } == ["a", "b"])

        await relaunched.deliver(name: "d", props: ["k": "a"], uniqueness: .daily, carriesCohort: false)
        #expect(await relaunched.pendingCount == 0)
        harness.advance(toNext: .day)
        await relaunched.deliver(name: "d", props: ["k": "a"], uniqueness: .daily, carriesCohort: false)
        #expect(await relaunched.pendingCount == 1)
    }

    @Test func aMovedEventStaysOneThroughAnotherDayWithoutANetwork() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals()
        harness.align(to: .day)
        await signals.deliver(name: "d", props: [:], uniqueness: .daily, carriesCohort: false)
        await offline(harness, signals)
        harness.advance(toNext: .day)
        await offline(harness, signals)
        await offline(harness, signals)
        harness.advance(toNext: .day)

        #expect(await harness.drain(signals).count == 1)
    }

    /// Sends what the test queued and loses the answer, so the server may have counted it.
    private func unanswered(_ harness: SignalsHarness, _ signals: MidgarSignals) async {
        harness.host.enqueue([.failing(.timedOut)])
        await signals.flush()
    }

    @Test func aDayWhoseAnswerWasLostIsLeftOutOnceTheNextDayHasItsOwn() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals()
        harness.align(to: .weekOfYear)
        await signals.noteActive()
        await unanswered(harness, signals)
        let number = harness.batchNumbers.last

        harness.clock.advance(by: 3_600 * 24)
        await signals.noteActive()
        harness.host.enqueue([acceptedReply])
        #expect(periods(await harness.drain(signals)) == ["day", "month", "week"])
        #expect(harness.sentBatches.suffix(2).map(\.count) == [1, 2])
        #expect(harness.batchNumbers.last == number)
        #expect(await signals.pendingCount == 0)
    }

    @Test func anEventWhoseAnswerWasLostDoesNotKeepTheNextDayFromHavingItsOwn() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals()
        harness.align(to: .day)
        await signals.deliver(name: "d", props: [:], uniqueness: .daily, carriesCohort: false)
        await unanswered(harness, signals)

        harness.advance(toNext: .day)
        #expect(await harness.drain(signals).isEmpty)
        #expect(await signals.pendingCount == 0)
        await signals.deliver(name: "d", props: [:], uniqueness: .daily, carriesCohort: false)

        #expect(await harness.drain(signals).count == 1)
        #expect(await signals.pendingCount == 0)
    }

    @Test func whatElseWasInABatchWithoutAnAnswerGoesOutAgainWhenItsDayIsOver() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals()
        harness.align(to: .day)
        await signals.deliver(name: "d", props: [:], uniqueness: .daily, carriesCohort: false)
        await signals.record("tap")
        await unanswered(harness, signals)
        let number = harness.batchNumbers.last

        harness.advance(toNext: .day)
        #expect(await harness.drain(signals).map(\.name) == ["tap"])
        #expect(harness.batchNumbers.last == number)
        #expect(await signals.pendingCount == 0)
    }

    @Test func anEventOfTheRunningWeekGoesOutAsItIs() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals()
        harness.align(to: .weekOfYear)
        await signals.deliver(name: "w", props: [:], uniqueness: .weekly, carriesCohort: false)
        await offline(harness, signals)
        harness.clock.advance(by: 3_600 * 24 * 3)
        await signals.deliver(name: "w", props: [:], uniqueness: .weekly, carriesCohort: false)

        #expect(await harness.drain(signals).count == 1)
    }

    @Test func whatIsSentOncePerInstallOrEveryTimeIsNeverDropped() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals()
        await signals.send(.funnelStep(step: .samplePlayed))
        await signals.send(.paywallCheckout(outcome: .failed, product: "com.example.pro"))
        await signals.send(.paywallCheckout(outcome: .failed, product: "com.example.pro"))
        await offline(harness, signals)

        harness.clock.advance(by: 3_600 * 24 * 400)
        let relaunched = harness.makeSignals()

        #expect(await harness.drain(relaunched).map(\.name) == ["funnel.step", "paywall.checkout", "paywall.checkout"])
    }

    @Test func anEveningInNewYorkAndTheMorningAfterAreOneDayAsOnTheServer() async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals()
        let format = ISO8601DateFormatter()
        harness.clock.set(try #require(format.date(from: "2027-01-12T21:30:00-05:00")))
        await signals.noteActive()
        harness.clock.set(try #require(format.date(from: "2027-01-13T08:00:00-05:00")))
        await signals.noteActive()
        #expect(await signals.pendingCount == 3)

        harness.clock.set(try #require(format.date(from: "2027-01-13T19:00:00-05:00")))
        await signals.noteActive()
        #expect(await signals.pendingCount == 4)
        #expect(MidgarSignals.activityCalendar.timeZone.secondsFromGMT() == 0)
        #expect(MidgarSignals.dayKey(harness.clock.now) == "2027-01-14")
    }
}
