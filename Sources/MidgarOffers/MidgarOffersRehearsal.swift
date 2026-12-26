#if DEBUG
import Foundation
import MidgarCore

/// A Debug launch that shows campaigns to the person holding the device, whoever they are and whatever the service says, so every place they appear in can be looked at in the real app before anything is on sale.
///
/// `MIDGAR_OFFERS_REHEARSAL` in the environment holds the campaign as the service serves it: `{"id": …, "deal": …, "where": …, "look": …, "words": …}`. Several of them, and prices in other apps, come as the parts of a document: `{"campaigns": […], "elsewhere": […]}`. The person counts as new and free, nothing is remembered or counted, and a product the App Store does not sell yet gets a made-up price of half the regular one.
struct MidgarOffersRehearsal {
    private struct Shop: MidgarOffersShop {
        let store: any MidgarOffersShop
        let campaigns: [MidgarCampaign]
        let elsewhere: [MidgarElsewhere]

        func offerPerson() async -> MidgarOfferPerson {
            let audiences = campaigns.map(\.audience) + elsewhere.map(\.audience)
            let country = audiences.lazy.compactMap(\.countries.first).first ?? "FI"
            return MidgarOfferPerson(tier: campaigns.first?.audience.tiers.first ?? .free, isKnown: true, ownedApps: audiences.reduce(into: []) { $0.formUnion($1.ownsAny) }, country: country)
        }

        func offerQuotes(for productIDs: Set<String>) async -> [String: MidgarOfferQuote]? {
            var quotes = await store.offerQuotes(for: productIDs) ?? [:]
            for deal in campaigns.map(\.deal) {
                switch deal {
                case .shelf(let product, let insteadOf):
                    let regular = quotes[insteadOf] ?? Self.quote(insteadOf, 10, "EUR")
                    quotes[insteadOf] = regular
                    quotes[product] = quotes[product] ?? Self.quote(product, regular.price / 2, regular.currencyCode ?? "EUR")
                case .gift(let product):
                    quotes[product] = quotes[product] ?? Self.quote(product, 5, "EUR")
                case .link, .unknown:
                    break
                }
            }
            return quotes
        }

        func offerEvents() async -> AsyncStream<MidgarOffersShopEvent> {
            AsyncStream { $0.finish() }
        }

        private static func quote(_ productID: String, _ price: Decimal, _ currency: String) -> MidgarOfferQuote {
            MidgarOfferQuote(productID: productID, price: price, displayPrice: price.formatted(.currency(code: currency)), currencyCode: currency)
        }
    }

    /// The store of a launch that has none.
    struct EmptyShop: MidgarOffersShop {
        func offerPerson() async -> MidgarOfferPerson { MidgarOfferPerson(tier: .free, isKnown: true) }
        func offerQuotes(for productIDs: Set<String>) async -> [String: MidgarOfferQuote]? { [:] }
        func offerEvents() async -> AsyncStream<MidgarOffersShopEvent> { AsyncStream { $0.finish() } }
    }

    static let key = "MIDGAR_OFFERS_REHEARSAL"

    let surroundings: MidgarOffers.Surroundings
    let shop: any MidgarOffersShop

    /// The rehearsal this launch asked for, or nil.
    init?(slug: String, shop store: any MidgarOffersShop, environment: [String: String] = ProcessInfo.processInfo.environment) {
        guard let asked = environment[Self.key] else {
            return nil
        }
        guard let payload = Self.document(of: asked, for: slug), let document = try? JSONDecoder().decode(MidgarOffersDocument.self, from: payload), !document.campaigns.isEmpty || !document.elsewhere.isEmpty else {
            MidgarLog.error("offers rehearsal: not a campaign", category: .config)
            return nil
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("offers-rehearsal-\(UUID().uuidString)")
        var memory = MidgarOffersMemory()
        memory.runs = 1
        memory.heardAt = Date()
        _ = MidgarStateFile(directory.appendingPathComponent("offers-memory-\(MidgarStateFile.safeName(slug)).json")).save(memory)
        _ = MidgarStateFile(directory.appendingPathComponent("offers-\(MidgarStateFile.safeName(slug)).jws")).write(Data("rehearsal".utf8))
        var surroundings = MidgarOffers.Surroundings()
        surroundings.open = { _ in payload }
        surroundings.signal = { _ in }
        surroundings.isTestInstall = { false }
        surroundings.directory = directory
        surroundings.suite = "offers-rehearsal"
        self.surroundings = surroundings
        shop = Shop(store: store, campaigns: document.campaigns, elsewhere: document.elsewhere)
    }

    /// The document an app would have read, from one campaign or from the parts that were asked for.
    private static func document(of asked: String, for slug: String) -> Data? {
        guard let written = try? JSONSerialization.jsonObject(with: Data(asked.utf8)) as? [String: Any] else {
            return nil
        }
        let parts = written["campaigns"] == nil && written["elsewhere"] == nil ? ["campaigns": [written]] : written
        return try? JSONSerialization.data(withJSONObject: parts.merging(["app": slug, "version": 1, "issuedAt": 0]) { $1 })
    }
}
#endif
