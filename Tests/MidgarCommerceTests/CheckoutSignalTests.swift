import Foundation
import StoreKit
import Testing
@testable import MidgarCommerce

/// `paywall.checkout`: each checkout counts when it starts and once more by how it ended, whichever way it was bought.
@Suite struct CheckoutSignalTests {
    @Test func aPurchaseCountsItsStartAndItsEnd() async throws {
        let h = StoreHarness()
        let bought = h.transaction()
        h.storeKit.setCurrent([.verified(bought)])
        h.storeKit.queue(.success(.verified(bought)))

        #expect(try await h.store.purchase(Products.pro) == .purchased)

        #expect(await h.signals.checkouts == [.pro(.started), .pro(.purchased)])
        #expect(await h.signals.purchases == [Products.pro])
    }

    @Test func anAskToBuyEndsAsPendingAndItsApprovalIsAPurchaseNotAnotherCheckout() async throws {
        let h = StoreHarness()
        h.storeKit.queue(.pending)
        #expect(try await h.store.purchase(Products.pro) == .pending)

        let approved = h.transaction()
        h.storeKit.setCurrent([.verified(approved)])
        h.storeKit.emit(.verified(approved))
        #expect(await eventually { await h.signals.purchases == [Products.pro] })

        #expect(await h.signals.checkouts == [.pro(.started), .pro(.pending)])
    }

    @Test func aCancelIsACancelWhetherStoreKitAnswersOrThrowsIt() async throws {
        let h = StoreHarness()
        h.storeKit.queue(.userCancelled)
        h.storeKit.fail(StoreKitError.userCancelled)
        h.storeKit.fail(CancellationError())

        for _ in 0..<3 {
            #expect(try await h.store.purchase(Products.pro) == .cancelled)
        }

        #expect(await h.signals.checkouts == [.pro(.started), .pro(.cancelled), .pro(.started), .pro(.cancelled), .pro(.started), .pro(.cancelled)])
    }

    @Test func aFailureCountsAsFailedAndIsThrown() async throws {
        let h = StoreHarness()
        h.storeKit.fail(StoreKitError.networkError(URLError(.notConnectedToInternet)))
        h.storeKit.fail(MidgarStoreError.unsupportedPlatform)
        h.storeKit.queue(.success(.unverified(h.transaction(), reason: "bad signature")))

        await #expect(throws: MidgarStoreError.self) { try await h.store.purchase(Products.pro) }
        await #expect(throws: MidgarStoreError.unsupportedPlatform) { try await h.store.purchase(Products.pro) }
        await #expect(throws: MidgarStoreError.unverifiedTransaction(productID: Products.pro)) { try await h.store.purchase(Products.pro) }

        #expect(await h.signals.checkouts == [.pro(.started), .pro(.failed), .pro(.started), .pro(.failed), .pro(.started), .pro(.failed)])
        #expect(await h.signals.purchases.isEmpty)
    }

    @Test func aPurchaseTheStoreRefusesToStartIsNoCheckout() async {
        let h = StoreHarness()
        let readOnly = StoreHarness(mode: .readOnly)

        await #expect(throws: MidgarStoreError.unknownProduct(Products.credits)) { try await h.store.purchase(Products.credits) }
        await #expect(throws: MidgarStoreError.readOnly) { try await readOnly.store.purchase(Products.pro) }

        #expect(await h.signals.checkouts.isEmpty)
        #expect(await readOnly.signals.checkouts.isEmpty)
    }

    @Test func aPurchaseBegunOnTheAppStorePageCountsLikeOneBegunInTheApp() async {
        let h = StoreHarness()
        h.storeKit.queue(.userCancelled)
        h.storeKit.intend(Products.pro)

        #expect(await eventually { await h.signals.checkouts == [.pro(.started), .pro(.cancelled)] })
    }

    @Test func aStoreKitViewCountsTheStartAndTheEndThroughItsTwoCallbacks() async throws {
        let h = StoreHarness()

        await h.store.noteCheckoutStarted(Products.pro)
        _ = try await h.store.complete(.success(.pending), of: Products.pro)
        await h.store.noteCheckoutStarted(Products.pro)
        #expect(try await h.store.complete(.failure(StoreKitError.userCancelled), of: Products.pro) == .cancelled)
        await h.store.noteCheckoutStarted(Products.credits)

        #expect(await h.signals.checkouts == [.pro(.started), .pro(.pending), .pro(.started), .pro(.cancelled)])
    }

    @Test func aPurchaseShownByTheCallerCountsOnce() async throws {
        let h = StoreHarness()

        _ = try await h.store.purchase(Products.pro) { _ in .pending }
        await #expect(throws: MidgarStoreError.self) {
            _ = try await h.store.purchase(Products.pro) { _ in throw StoreKitError.unknown }
        }

        #expect(await h.signals.checkouts == [.pro(.started), .pro(.pending), .pro(.started), .pro(.failed)])
    }
}
