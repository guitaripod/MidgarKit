import Foundation
import MidgarOffers
import Testing
@testable import MidgarCommerce

/// Something a person was given opens the app like something they bought, and the offers know the difference.
@Suite struct GivenTests {
    private static let soon = commerceEpoch.addingTimeInterval(30 * 86_400)

    private func harness(_ entries: [String]) async -> StoreHarness {
        let h = StoreHarness()
        h.ledger.serve(midgarId: FakeIdentity.first, entries)
        await h.store.refresh()
        return h
    }

    @Test func aFriendsPassOpensTheAppAndIsATrial() async {
        let h = await harness([FakeLedger.entry(entitlement: "pro", productId: "test.pass.pro", kind: "subscription", expires: Self.soon, granted: "pass")])
        #expect(await h.store.isEntitled(to: "pro"))
        #expect(await h.store.entitlements.map(\.gift) == [.pass])
        let person = await h.store.offerPerson()
        #expect(person.tier == .trial && person.isKnown)
        #expect(person.owns.isEmpty && person.rents.isEmpty && person.ownedApps == [])
    }

    /// The month is over: they are as new to the app's prices as before it, not someone who left.
    @Test func afterAPassSomeoneIsAsFreeAsBefore() async {
        let h = await harness([FakeLedger.entry(entitlement: "pro", productId: "test.pass.pro", kind: "subscription", expires: Self.soon, granted: "pass")])
        _ = await h.store.offerPerson()
        h.ledger.serve(midgarId: FakeIdentity.first)
        await h.store.refresh()
        #expect(await h.store.offerPerson().tier == .free)
    }

    @Test(arguments: ["reward", "gift"]) func aRewardOrAGiftIsOwned(_ kind: String) async {
        let h = await harness([FakeLedger.entry(entitlement: "pro", productId: "test.\(kind).pro", kind: "non_consumable", granted: kind)])
        let person = await h.store.offerPerson()
        #expect(person.tier == .owner && person.owns == ["pro"] && person.ownedApps == ["app-test"])
        #expect(await h.store.entitlements.map(\.gift) == [MidgarEntitlement.Gift(rawValue: kind)])
    }

    @Test func whoeverBuysDuringAPassIsAnOwner() async {
        let h = await harness([
            FakeLedger.entry(entitlement: "pro", productId: "test.pass.pro", kind: "subscription", expires: Self.soon, granted: "pass"),
            FakeLedger.entry(entitlement: "pro", productId: "pro.lifetime", kind: "non_consumable")
        ])
        #expect(await h.store.entitlements.map(\.gift) == [nil])
        #expect(await h.store.offerPerson().tier == .owner)
    }

    /// A kind this version has never heard of still opens the app, as something paid for.
    @Test func anUnknownKindOfGiftStillCounts() async {
        let h = await harness([FakeLedger.entry(entitlement: "pro", productId: "x", kind: "non_consumable", granted: "prize")])
        #expect(await h.store.isEntitled(to: "pro"))
        #expect(await h.store.offerPerson().tier == .owner)
    }
}
