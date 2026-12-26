import Foundation
@testable import MidgarOffers
import MidgarStage
import Testing
@testable import MidgarPortal

private let own = MidgarHeroColor(hex: 0x4F7BFF)

private func room(_ stock: StoreStock, installed: Set<String> = [], host: String? = "flaccy") -> StoreRoom {
    StoreRoom(stock, catalog: CatalogService.bundledApps(), installed: installed, host: host, hostName: "Flaccy", own: own)
}

@Suite("What the store holds")
struct StoreRoomTests {
    @Test("a store with nothing for this person is empty, and so is every shelf")
    func nothing() {
        #expect(room(StoreStock()).isEmpty)
        #expect(room(StoreStock(standing: MidgarPassStanding(days: 30, count: 3, left: 3, owns: false))).isEmpty)
    }

    @Test("a price in another app names the app that earned it, this one first, and never an amount")
    func prices() throws {
        let price = MidgarOwnerPrice(app: "solar-beam", because: ["embr", "flaccy"])
        let card = try #require(room(StoreStock(elsewhere: [price])).forYou.first)
        #expect(card.title == "Solar Beam" && card.body == "You have Flaccy, so it costs you less." && card.price == nil)
        #expect(room(StoreStock(elsewhere: [price]), host: "helia").forYou.first?.body == "You have Embr, so it costs you less.")
        guard case .app(let app) = card.goods else { throw CancellationError() }
        #expect(card.action == "VIEW")
        #expect(room(StoreStock(elsewhere: [price]), installed: [app.bundleId.lowercased()]).forYou.first?.action == "OPEN")
    }

    @Test("an app nobody can name is left out")
    func unknown() {
        #expect(room(StoreStock(elsewhere: [MidgarOwnerPrice(app: "nothing", because: ["flaccy"]), MidgarOwnerPrice(app: "helia", because: ["nothing"])])).isEmpty)
    }

    @Test("the ring stands with what comes next, and with the apps to pick from")
    func passes() throws {
        let standing = MidgarPassStanding(days: 30, count: 3, left: 2, owns: true)
        let passes = try #require(room(StoreStock(standing: standing, rewards: ["helia", "nothing", "solar-beam"])).passes)
        #expect(passes.headline == "2 passes to give" && passes.action == "Send a Pass")
        #expect(passes.rewards.map(\.shortName) == ["Helia", "Solar Beam"])
        #expect(passes.ring.own == own && passes.ring.hasRoom)
    }

    @Test("a gift that is sold opens the gifts, and once none is, a card looks after the ones that were given")
    @MainActor
    func gifts() throws {
        let given = MidgarGiftStanding(given: [MidgarGift(id: "a", entitlement: "pro", state: .waiting, madeAt: .now)])
        var stock = try StoreFixtures.fullStock()
        stock.gifts = given
        let sold = room(stock).gifts
        #expect(sold.count == 1)
        guard case .gifts(let offer?) = sold.first?.wish else { throw CancellationError() }
        #expect(offer.isGift)

        let kept = room(StoreStock(gifts: given))
        #expect(!kept.isEmpty && kept.gifts.map(\.title) == ["Gifts you gave"] && kept.gifts.first?.body == "1 not opened yet")
        guard case .gifts(nil) = kept.gifts.first?.wish else { throw CancellationError() }
        #expect(kept.gifts.first?.price == nil)
        #expect(room(StoreStock(gifts: MidgarGiftStanding(received: [MidgarGiftReceived(entitlement: "pro", at: .now)]))).isEmpty)
    }
}
