import Foundation
import Testing
@testable import MidgarCommerce

/// How often the store asks the ledger: once for a launch however many ask at the same time, and at a return to the front only when the answer can tell something new.
@Suite struct LedgerAskTests {
    /// A ledger that knows the test's Midgar ID and has nothing for it.
    private func answeringLedger() -> FakeLedger {
        let ledger = FakeLedger()
        ledger.serve(midgarId: FakeIdentity.first)
        return ledger
    }

    /// A store that has caught up for its launch, with the ledger's answer.
    private func launched(_ ledger: FakeLedger) async -> StoreHarness {
        let h = StoreHarness(ledger: ledger)
        await h.store.refresh()
        return h
    }

    @Test func aLaunchWhoseAppAsksTooSendsOneRequest() async {
        let ledger = answeringLedger()
        let storeKit = FakeStoreKit()
        storeKit.hold()
        let h = StoreHarness(storeKit: storeKit, ledger: ledger)
        let first = Task { await h.store.refresh() }
        let second = Task { await h.store.refresh() }
        #expect(await eventually { await h.store.ledgerWanted })
        storeKit.letGo()
        await first.value
        await second.value
        await h.store.catchUp()

        #expect(ledger.entitlementQueries.count == 1)
    }

    @Test func aCallThatComesAfterTheRequestLeftGetsOneOfItsOwn() async {
        let ledger = answeringLedger()
        ledger.hold()
        let h = StoreHarness(ledger: ledger)
        #expect(await eventually { ledger.entitlementQueries.count == 1 })
        let late = Task { await h.store.refresh() }
        #expect(await eventually { await h.store.rerunRequested })
        ledger.letGo()
        await late.value

        #expect(ledger.entitlementQueries.count == 2)
    }

    @Test func aReturnToTheFrontAsksOnceTheAnswerIsOld() async {
        let ledger = answeringLedger()
        let h = await launched(ledger)
        let asked = ledger.entitlementQueries.count

        await h.store.catchUp()
        h.clock.advance(MidgarStore.ledgerAnswerLifetime - 1)
        await h.store.catchUp()
        #expect(ledger.entitlementQueries.count == asked)

        h.clock.advance(1)
        await h.store.catchUp()
        #expect(ledger.entitlementQueries.count == asked + 1)
    }

    @Test func anAnswerFromTheFutureCountsForNothing() async {
        let ledger = answeringLedger()
        let h = await launched(ledger)
        let asked = ledger.entitlementQueries.count

        h.clock.advance(-3600)
        await h.store.catchUp()

        #expect(ledger.entitlementQueries.count == asked + 1)
    }

    @Test func aReturnThatFindsStoreKitChangedAsksAtOnce() async {
        let ledger = answeringLedger()
        let h = StoreHarness(ledger: ledger)
        h.storeKit.setCurrent([.verified(h.transaction())])
        await h.store.refresh()
        let asked = ledger.entitlementQueries.count

        h.storeKit.setCurrent([])
        await h.store.catchUp()

        #expect(ledger.entitlementQueries.count == asked + 1)
        #expect(!(await h.store.isEntitled(to: "pro")))
    }

    @Test func aReturnUnderAnotherMidgarIdAsksAtOnce() async {
        let ledger = answeringLedger()
        let h = await launched(ledger)
        let asked = ledger.entitlementQueries.count

        h.identity.set(FakeIdentity.second)
        ledger.serve(midgarId: FakeIdentity.second)
        await h.store.catchUp()

        #expect(ledger.entitlementQueries.count == asked + 1)
        #expect(h.storedLedger?.midgarId == FakeIdentity.second.lowercased())
    }

    @Test func anUnansweredRequestIsMadeAgainAtTheNextReturn() async {
        let ledger = answeringLedger()
        let h = await launched(ledger)
        ledger.setEntitlementsReply(.unreachable)
        await h.store.refresh()
        let asked = ledger.entitlementQueries.count

        ledger.serve(midgarId: FakeIdentity.first)
        await h.store.catchUp()

        #expect(ledger.entitlementQueries.count == asked + 1)
    }

    @Test func aRetryAsksOnlyOnceAReportGotThrough() async throws {
        let ledger = answeringLedger()
        ledger.setReportReply(.unreachable)
        let h = await launched(ledger)
        let bought = h.transaction()
        h.storeKit.setCurrent([.verified(bought)])
        h.storeKit.queue(.success(.verified(bought)))
        _ = try await h.store.purchase(Products.pro)
        #expect(await eventually { h.sleeper.requested.count == 1 })
        let asked = ledger.entitlementQueries.count

        h.sleeper.releaseAll()
        #expect(await eventually { h.sleeper.requested.count == 2 })
        #expect(ledger.entitlementQueries.count == asked)

        ledger.setReportReply(.accepted)
        h.sleeper.releaseAll()
        #expect(await eventually { ledger.entitlementQueries.count == asked + 1 })
        #expect(h.pendingReports.isEmpty)
    }
}
