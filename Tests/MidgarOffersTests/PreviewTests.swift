import Foundation
import Testing
@testable import MidgarOffers

/// What Libra shows before he may publish has to be what the apps would do.
struct PreviewTests {
    private func preview(_ changes: [String: Any] = [:]) throws -> MidgarOfferPreview {
        let desk: [String: Any] = campaignJSON("winter", changes).merging(["app": "flaccy", "name": "Winter", "tellAt": 10]) { $1 }
        return try #require(MidgarOfferPreview(campaign: JSONSerialization.data(withJSONObject: desk), appName: "Flaccy", price: "€2", regular: "€3", now: testNow))
    }

    private func seen(_ preview: MidgarOfferPreview, _ eyes: MidgarOfferPreview.Eyes) -> Set<MidgarOfferPlace> {
        Set(preview.sight(of: eyes).places.keys)
    }

    @Test func whoeverMayBuySeesItEverywhereAndWhoeverPaidIsLeftAlone() throws {
        let preview = try preview()
        #expect(seen(preview, .neverPaid) == [.crown, .ribbon, .paywall, .store])
        #expect(seen(preview, .lapsed) == [.crown, .ribbon, .paywall, .store])
        #expect(seen(preview, .paidForSomethingElse) == [.paywall, .store])
        for eyes in [MidgarOfferPreview.Eyes.subscriber, .owner, .family] {
            #expect(seen(preview, eyes).isEmpty && preview.sight(of: eyes).reason == .owned, "\(eyes)")
        }
        #expect(seen(preview, .notSure).isEmpty && preview.sight(of: .notSure).reason == .notSure)
    }

    @Test func theWordsCarryTheNameAndThePrices() throws {
        let offer = try #require(try preview().sight(of: .neverPaid).places[.paywall])
        #expect(offer.title == "Flaccy for €2" && offer.body == "It was €3.")
    }

    /// Everything else a campaign asks for is met, so only what a person paid for decides what the preview says.
    @Test func theOtherWishesOfACampaignAreMet() throws {
        let wishes = who(["ownsAny": ["helia"], "ownsNone": ["embr"], "installedBefore": "2026-06-01", "countries": ["JP"], "platforms": ["macos"], "share": 0.01])
        #expect(try !seen(preview(wishes.merging(["minVersion": "9.9"]) { $1 }), .neverPaid).isEmpty)
    }

    @Test func aGiftAndALinkAreShownToo() throws {
        #expect(try seen(preview(["deal": ["kind": "gift", "product": Goods.gift], "words": ["en": ["title": "A gift", "body": "Give it", "action": "Give", "detail": ""]]]), .neverPaid).count == 4)
        #expect(try seen(preview(["deal": ["kind": "link", "url": "https://midgarcorp.cc"], "words": ["en": ["title": "Look", "body": "Here", "action": "Go", "detail": ""]]]), .neverPaid).count == 4)
    }

    @Test func oneThatIsOverOrNoCampaignSaysSo() throws {
        let over = try preview(["until": "2026-12-20"]).sight(of: .neverPaid)
        #expect(over.isOver && over.places.isEmpty)
        #expect(MidgarOfferPreview(campaign: Data("{}".utf8), appName: "Flaccy", price: "€2", regular: "€3") == nil)
    }
}
