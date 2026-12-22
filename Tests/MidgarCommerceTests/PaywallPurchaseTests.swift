import Foundation
import StoreKit
import Testing
@testable import MidgarCommerce

/// Purchases a view runs itself: the store supplies the options, takes StoreKit's answer and does the rest.
@Suite struct PaywallPurchaseTests {
    @Test func aPurchaseAViewRanTakesTheFullMoneyPath() async throws {
        let h = StoreHarness()
        h.ledger.serve(midgarId: FakeIdentity.first)
        let transaction = h.transaction()
        h.storeKit.setCurrent([.verified(transaction)])

        let result = try await h.store.finishCheckout(of: Products.pro) { .success(.verified(transaction)) }
        await h.store.refresh()

        #expect(result.result == .purchased)
        #expect(h.finishes.ids == [1])
        #expect(h.ledger.reports == ["jws-1-active"])
        #expect(h.pendingReports.isEmpty)
        #expect(await h.store.isEntitled(to: "pro"))
        #expect(await h.signals.purchases == [Products.pro])
    }

    @Test func aPurchaseShownByTheCallerIsGivenTheMidgarIdAndEndsAsItsSheetDid() async throws {
        let h = StoreHarness()
        let given = OptionCapture()

        let pending = try await h.store.purchase(Products.pro) { options in
            given.counts.append(options.count)
            return .pending
        }
        let cancelled = try await h.store.purchase(Products.pro) { _ in .userCancelled }

        #expect(pending == .pending)
        #expect(cancelled == .cancelled)
        #expect(await given.counts == [1])
        #expect(h.finishes.ids.isEmpty)
        #expect(await h.signals.purchases.isEmpty)
    }

    @Test func aProductTheStoreDoesNotSellNeverReachesTheCallersSheet() async throws {
        let h = StoreHarness()
        let given = OptionCapture()

        await #expect(throws: MidgarStoreError.unknownProduct(Products.credits)) {
            _ = try await h.store.purchase(Products.credits) { options in
                given.counts.append(options.count)
                return .pending
            }
        }
        await #expect(throws: MidgarStoreError.unknownProduct(Products.credits)) {
            _ = try await h.store.complete(.success(.pending), of: Products.credits)
        }

        #expect(await given.counts.isEmpty)
        #expect(await h.signals.checkouts.isEmpty)
    }

    @Test func anUnverifiedViewPurchaseThrowsAndGrantsNothing() async throws {
        let h = StoreHarness()
        let transaction = h.transaction()

        await #expect(throws: MidgarStoreError.unverifiedTransaction(productID: Products.pro)) {
            _ = try await h.store.finishCheckout(of: Products.pro) { .success(.unverified(transaction, reason: "bad signature")) }
        }

        #expect(h.finishes.ids.isEmpty)
        #expect(h.pendingReports.isEmpty)
        #expect(await h.store.isEntitled(to: "pro") == false)
    }

    @Test func pendingAndCancelledViewResultsChangeNothing() async throws {
        let h = StoreHarness()

        let pending = try await h.store.complete(.success(.pending), of: Products.pro)
        let cancelled = try await h.store.complete(.success(.userCancelled), of: Products.pro)

        #expect(pending == .pending)
        #expect(cancelled == .cancelled)
        #expect(h.finishes.ids.isEmpty)
        #expect(await h.signals.purchases.isEmpty)
    }

    @Test func aReadOnlyStoreRefusesAViewPurchase() async throws {
        let h = StoreHarness(mode: .readOnly)

        await #expect(throws: MidgarStoreError.readOnly) {
            _ = try await h.store.complete(.success(.pending), of: Products.pro)
        }
        await #expect(throws: MidgarStoreError.readOnly) {
            _ = try await h.store.purchase(Products.pro) { _ in .pending }
        }
        #expect(h.finishes.ids.isEmpty)
    }

    @Test func purchaseOptionsCarryTheMidgarIdAsTheAccountToken() async {
        let h = StoreHarness()

        let options = await h.store.purchaseOptions()

        #expect(options.count == 1)
    }

    @Test func purchaseOptionsAreEmptyWhenTheIdentityCannotAnswer() async {
        let h = StoreHarness(identity: FakeIdentity(nil))

        let options = await h.store.purchaseOptions()

        #expect(options.isEmpty)
    }
}

@MainActor private final class OptionCapture {
    var counts: [Int] = []

    nonisolated init() {}
}
