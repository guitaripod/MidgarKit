import Foundation
import XCTest
@testable import MidgarOffers
@testable import MidgarPortal

/// A store with something on every shelf but the last, as Flaccy would have it for an owner.
@MainActor
enum StoreFixtures {
    static func fullStock() throws -> StoreStock {
        StoreStock(
            offers: [
                try offer("sound", "waveform", "#FF7A45", ["kind": "shelf", "product": "a", "insteadOf": "b"], "Flaccy Pro, for a long time with it", "You have listened since spring. This is my thank you.", "See Pro", price: "€19.99", regular: "€34.99"),
                try offer("give", "gift.fill", "#F5C451", ["kind": "gift", "product": "c"], "Give Flaccy Pro", "A friend opens your link and has it for good.", "Give It", price: "€24.99", regular: nil)
            ],
            elsewhere: [MidgarOwnerPrice(app: "solar-beam", because: ["flaccy"]), MidgarOwnerPrice(app: "helia", because: ["flaccy"])],
            standing: MidgarPassStanding(days: 30, count: 3, left: 2, owns: true, passes: [MidgarPass(id: "a", app: "flaccy", state: .bought, sentAt: Date(), boughtAt: Date(), readyAt: Date())]),
            rewards: ["app-of-the-dead", "double-kick", "dream-eater", "helia", "pay-day", "solar-beam"]
        )
    }

    private static func offer(_ id: String, _ symbol: String, _ tint: String, _ deal: [String: Any], _ title: String, _ body: String, _ action: String, price: String, regular: String?) throws -> MidgarOffer {
        let words = ["title": title, "body": body, "action": action]
        let json: [String: Any] = ["id": id, "who": [:], "deal": deal, "where": ["store"], "look": ["tint": tint, "symbol": symbol], "words": ["en": words]]
        let campaign = try JSONDecoder().decode(MidgarCampaign.self, from: JSONSerialization.data(withJSONObject: json))
        func quote(_ text: String) -> MidgarOfferQuote { MidgarOfferQuote(productID: id, price: 1, displayPrice: text, currencyCode: "EUR") }
        return try XCTUnwrap(MidgarOffer(campaign, words: MidgarOfferWords(title: title, body: body, action: action, detail: nil), price: quote(price), regular: regular.map(quote), device: .current))
    }
}
