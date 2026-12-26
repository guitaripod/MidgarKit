import Foundation
import MidgarOffers
import Testing
@testable import MidgarCommerce

/// What the store does with products it was not built with, and what it tells the offers.
@Suite struct StoreOffersTests {
    private static let shelf = "app.midgar.test.shelf.pro.winter"
    private static let gift = "app.midgar.test.gift.pro"

    private func arrive(_ transactions: [StoreTransaction], in h: StoreHarness) async {
        h.storeKit.setCurrent(transactions.map { .verified($0) })
        await h.store.refresh()
    }

    @Test func aShelfUnlocksWhatItsNameSaysAndIsReportedLikeAnyPurchase() async throws {
        let h = StoreHarness()
        h.ledger.serve(midgarId: FakeIdentity.first)
        let bought = h.transaction(id: 9, product: Self.shelf)
        h.storeKit.queue(.success(.verified(bought)))
        h.storeKit.setCurrent([.verified(bought)])

        #expect(try await h.store.purchase(Self.shelf) == .purchased)
        #expect(await h.store.isEntitled(to: "pro"))
        #expect(await eventually { h.ledger.reports == ["jws-9-active"] })
        #expect(h.finishes.ids == [9])
        #expect(await h.signals.purchases == [Self.shelf])
    }

    @Test(arguments: ["app.midgar.test.shelf.ultra.winter", "app.midgar.test.shelf.pro", "app.midgar.test.gift.ultra", "app.midgar.test.credits"])
    func aProductOfAThingTheAppDoesNotSellIsLeftAlone(product: String) async {
        let h = StoreHarness()
        await #expect(throws: MidgarStoreError.unknownProduct(product)) { try await h.store.purchase(product) }
        await arrive([h.transaction(id: 3, product: product)], in: h)
        #expect(await h.store.entitlements.isEmpty)
        #expect(await h.store.offerQuotes(for: [product]) == [:])
    }

    @Test func aGiftIsBoughtAndReportedAndUnlocksNothingHere() async throws {
        let h = StoreHarness()
        let bought = h.transaction(id: 4, product: Self.gift, kind: .consumable)
        h.storeKit.queue(.success(.verified(bought)))
        #expect(try await h.store.purchase(Self.gift) == .purchased)
        #expect(await h.store.entitlements.isEmpty)
        #expect(await eventually { h.ledger.reports == ["jws-4-active"] })
    }

    @Test func theGiftsLearnWhatBecameOfThePayment() async throws {
        let h = StoreHarness()
        h.storeKit.queue(.success(.verified(h.transaction(id: 5, product: Self.gift, kind: .consumable))))
        #expect(await h.store.buyGift(Self.gift) == .paid(transactionID: "5"))
        h.storeKit.queue(.pending)
        #expect(await h.store.buyGift(Self.gift) == .waiting)
        h.storeKit.queue(.userCancelled)
        #expect(await h.store.buyGift(Self.gift) == .cancelled)
        #expect(await h.store.buyGift("app.midgar.test.gift.ultra") == .failed)
    }

    @Test func aRefundedShelfLocksAgain() async {
        let h = StoreHarness()
        await arrive([h.transaction(id: 9, product: Self.shelf)], in: h)
        #expect(await h.store.isEntitled(to: "pro"))
        await arrive([], in: h)
        #expect(await !h.store.isEntitled(to: "pro"))
    }

    @Test func thePersonIsKnownOnlyOnceStoreKitAndTheLedgerBothSpoke() async {
        let h = StoreHarness()
        await h.store.refresh()
        #expect(await !h.store.offerPerson().isKnown)
        h.ledger.serve(midgarId: FakeIdentity.first)
        await h.store.refresh()
        let person = await h.store.offerPerson()
        #expect(person == MidgarOfferPerson(tier: .free, isKnown: true, ownedApps: [], country: nil))
    }

    @Test func theTierSaysWhetherSomethingIsOwnedRentedOrGone() async {
        let h = StoreHarness()
        h.ledger.serve(midgarId: FakeIdentity.first)
        await arrive([h.transaction(id: 1, product: Products.monthly, kind: .autoRenewableSubscription, expires: commerceEpoch.addingTimeInterval(86_400))], in: h)
        var person = await h.store.offerPerson()
        #expect(person.tier == .subscriber)
        #expect(person.rents == ["pro"])
        #expect(person.owns.isEmpty)

        await arrive([h.transaction(id: 2)], in: h)
        person = await h.store.offerPerson()
        #expect(person.tier == .owner)
        #expect(person.owns == ["pro"])

        await arrive([], in: h)
        #expect(await h.store.offerPerson().tier == .lapsed)
    }

    @Test func theAppsSomeoneHasSomethingInComeFromTheLedger() async {
        let h = StoreHarness()
        h.ledger.serve(midgarId: FakeIdentity.first, [
            FakeLedger.entry(app: "embr", entitlement: "pro", productId: "a", kind: "non_consumable"),
            FakeLedger.entry(app: "helia", entitlement: "pro", productId: "b", kind: "subscription", expires: commerceEpoch.addingTimeInterval(-60)),
            FakeLedger.entry(app: "flaccy", entitlement: "pro", productId: "c", kind: "subscription", expires: commerceEpoch.addingTimeInterval(60))
        ])
        await h.store.refresh()
        #expect(await h.store.offerPerson().ownedApps == ["embr", "flaccy"])
        #expect(await h.store.offerPerson().tier == .free)
    }

    @Test func theOffersHearOfTheTapThePurchaseAndTheChange() async throws {
        let h = StoreHarness()
        h.ledger.serve(midgarId: FakeIdentity.first)
        let heard = await h.store.offerEvents()
        let bought = h.transaction(id: 9, product: Self.shelf)
        h.storeKit.queue(.success(.verified(bought)))
        h.storeKit.setCurrent([.verified(bought)])
        _ = try await h.store.purchase(Self.shelf)
        var events: [MidgarOffersShopEvent] = []
        for await event in heard {
            if event != .changed { events.append(event) }
            if events.count == 2 { break }
        }
        #expect(events == [.asked(productID: Self.shelf), .bought(productID: Self.shelf)])
    }

    @Test func aPriceIsTheAppStoresOwn() async {
        let h = StoreHarness()
        h.storeKit.setCatalog([StoreProduct(id: Self.shelf, displayName: "Pro", description: "", displayPrice: "€2", price: 2, currencyCode: "EUR")])
        #expect(await h.store.offerQuotes(for: [Self.shelf]) == [Self.shelf: MidgarOfferQuote(productID: Self.shelf, price: 2, displayPrice: "€2", currencyCode: "EUR")])
    }
}
