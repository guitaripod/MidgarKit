#if DEBUG
import Foundation
import MidgarCore
import Testing
@testable import MidgarOffers

@Suite @MainActor struct RehearsalTests {
    private func rehearse(_ campaign: [String: Any], in world: World) async throws -> MidgarOffers {
        let asked = String(decoding: try JSONSerialization.data(withJSONObject: campaign), as: UTF8.self)
        let rehearsal = try #require(MidgarOffersRehearsal(slug: "flaccy", shop: world.shop, environment: ["MIDGAR_OFFERS_REHEARSAL": asked]))
        var surroundings = rehearsal.surroundings
        surroundings.device = { testDevice }
        surroundings.followsForeground = false
        let offers = MidgarOffers(slug: "flaccy", http: MidgarHTTPClient(configuration: MidgarHTTPConfiguration(appID: "flaccy", session: .shared)), shop: rehearsal.shop, surroundings: surroundings)
        offers.start()
        for _ in 0..<200 where offers.offer(at: .crown) == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        offers.stop()
        return offers
    }

    @Test func aCampaignShowsEverywhereToAnOwnerWithAPriceThatDoesNotExistYet() async throws {
        let world = World(shop: FakeShop(MidgarOfferPerson(tier: .owner, isKnown: false, owns: ["pro"])))
        world.shop.price([Goods.regular: Goods.quote(Goods.regular, 3)])
        let offers = try await rehearse(campaignJSON(), in: world)
        for place in MidgarOfferPlace.allCases {
            let offer = try #require(offers.offer(at: place), "\(place)")
            #expect(offer.price?.price == 1.5 && offer.regular?.price == 3)
        }
        #expect(offers.surroundings.directory != MidgarStateFile.defaultDirectory)
    }

    @Test func aWholeStoreIsRehearsedAtOnce() async throws {
        let parts: [String: Any] = [
            "campaigns": [campaignJSON(), campaignJSON("gift", ["deal": ["kind": "gift", "product": Goods.gift], "where": ["store"], "words": ["en": ["title": "Give {app}", "body": "For {price}.", "action": "Give"]]])],
            "elsewhere": [["app": "embr", "campaign": "owners", "until": NSNull(), "who": ["ownsAny": ["flaccy"]]]]
        ]
        let offers = try await rehearse(parts, in: World())
        #expect(offers.stock.map(\.id) == ["gift", "winter"])
        #expect(offers.pricesElsewhere == [MidgarOwnerPrice(app: "embr", because: ["flaccy"])])
    }

    @Test func nothingIsRehearsedUnlessTheLaunchAsksForIt() {
        let shop = FakeShop()
        #expect(MidgarOffersRehearsal(slug: "flaccy", shop: shop, environment: [:]) == nil)
        #expect(MidgarOffersRehearsal(slug: "flaccy", shop: shop, environment: ["MIDGAR_OFFERS_REHEARSAL": "winter"]) == nil)
    }
}
#endif
