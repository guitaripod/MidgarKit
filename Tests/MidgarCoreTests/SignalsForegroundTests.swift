import Foundation
import Testing
@testable import MidgarCore

/// These post the system's own notifications, which every instance that follows the app hears, so they run one at a time.
@Suite(.serialized) struct SignalsForegroundTests {
    private func post(_ name: Notification.Name) {
        NotificationCenter.default.post(name: name, object: nil)
    }

    @Test func aLaunchCountsAsActiveOnlyOnceTheAppIsInFront() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let signals = harness.makeSignals()
        signals.followForeground()
        await signals.startDiagnostics()
        #expect(await signals.pendingCount == 0)

        post(MidgarForegroundObserver.name)
        #expect(await eventually { await signals.pendingCount == 3 })

        post(MidgarForegroundObserver.name)
        let sent = await harness.drain(signals)
        #expect(sent.map(\.name) == ["app.active", "app.active", "app.active"])
    }

    @Test func leavingTheForegroundSendsAVisitThatWasShorterThanAnyTimer() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue([acceptedReply])
        let signals = harness.makeSignals()
        signals.followForeground()
        post(MidgarForegroundObserver.name)
        #expect(await eventually { await signals.pendingCount == 3 })
        #expect(harness.host.requests.isEmpty)

        post(MidgarForegroundObserver.backgroundName)
        #expect(await eventually { await signals.pendingCount == 0 })
        #expect(harness.sentBatches.map(\.count) == [3])
        #expect(harness.ledgerFileExists)
    }

    @Test func leavingTheForegroundWithoutANetworkKeepsTheVisitOnDisk() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue([.failing(.notConnectedToInternet)])
        let signals = harness.makeSignals()
        await signals.noteActive()

        signals.sendBeforeSuspension()
        #expect(await eventually { harness.host.requests.count == 1 })
        await signals.waitForIdle()

        #expect(await harness.makeSignals().pendingCount == 3)
    }
}
