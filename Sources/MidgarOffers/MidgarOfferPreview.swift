import Foundation

/// Shows what a campaign does before anyone sees it: the apps' own rules, asked for people who are not there. Libra draws it before he may publish.
///
/// Prices belong to the App Store, and a product may not be on sale yet, so the caller hands over the two it wants to see. Everything else is decided by ``MidgarOffersResolver``, the same as on a phone.
public struct MidgarOfferPreview: Sendable {
    /// The people a campaign has to be right for. Whoever paid comes last, since an offer can only hurt there.
    public enum Eyes: String, Sendable, CaseIterable {
        /// Uses the app and never paid.
        case neverPaid
        /// Had it once, in a free week or a subscription that ended.
        case lapsed
        /// Bought something else in the app.
        case paidForSomethingElse
        case subscriber
        /// Bought it for good, a long time ago or yesterday.
        case owner
        /// Has it because someone in the family bought it.
        case family
        /// The app could not find out yet what they own.
        case notSure
    }

    /// What one of them meets.
    public struct Sight: Sendable, Equatable {
        /// The offer in each place it shows, and nothing for a place it does not.
        public var places: [MidgarOfferPlace: MidgarOffer]
        /// Why they see nothing, or nil when they see it, when its last day has passed, or when it needs a product that has none.
        public var reason: MidgarOfferReason?
        /// Its last day has passed.
        public var isOver: Bool
    }

    private let campaign: MidgarCampaign
    private let appName: String
    private let language: String
    private let price: String
    private let regular: String
    private let now: Date

    /// Nil when `campaign` is not one an app could read.
    ///
    /// - Parameters:
    ///   - campaign: The campaign as the offers desk keeps it, in JSON.
    ///   - price: What the offer costs, as the App Store would write it.
    ///   - regular: What it costs without the offer.
    public init?(campaign: Data, appName: String, language: String = "en", price: String, regular: String, now: Date = Date()) {
        guard let campaign = try? JSONDecoder().decode(MidgarCampaign.self, from: campaign) else {
            return nil
        }
        self.campaign = campaign
        self.appName = appName
        self.language = language
        self.price = price
        self.regular = regular
        self.now = now
    }

    public func sight(of eyes: Eyes) -> Sight {
        let resolver = MidgarOffersResolver(app: "", person: person(eyes), device: device, quotes: quotes, memory: memory, isFirstRun: false, hadRibbon: false, now: now)
        let resolution = resolver.resolve([campaign])
        let verdict = resolution.verdicts[campaign.id]
        guard case .held(let reason) = verdict else {
            return Sight(places: resolution.shown, reason: nil, isOver: verdict == .over)
        }
        return Sight(places: resolution.shown, reason: reason, isOver: false)
    }

    /// The person behind a pair of eyes, who meets every other wish of the campaign, so only what they paid for decides.
    private func person(_ eyes: Eyes) -> MidgarOfferPerson {
        let thing = campaign.deal.product.flatMap { MidgarShelf.entitlement(of: $0) ?? MidgarShelf.gift(of: $0) }
        let has = Set([thing ?? "everything"])
        var person = MidgarOfferPerson(tier: .free, isKnown: true, ownedApps: campaign.audience.ownsAny, country: campaign.audience.countries.min() ?? "FI")
        switch eyes {
        case .neverPaid: break
        case .lapsed: person.tier = .lapsed
        case .paidForSomethingElse: (person.tier, person.owns) = (.owner, ["something else"])
        case .subscriber: (person.tier, person.rents) = (.subscriber, has)
        case .owner, .family: (person.tier, person.owns) = (.owner, has)
        case .notSure: person.isKnown = false
        }
        return person
    }

    private var device: MidgarOfferDevice {
        let latest = campaign.audience.installedBefore.flatMap { Self.noon(of: $0)?.addingTimeInterval(-2 * 86_400) } ?? now
        return MidgarOfferDevice(
            languages: [language],
            platform: campaign.audience.platforms.contains("ios") ? "ios" : campaign.audience.platforms.min() ?? "ios",
            version: campaign.minVersion ?? "1.0",
            installedAt: min(latest, now.addingTimeInterval(-60 * 86_400)),
            appName: appName,
            locale: Locale(identifier: language),
            timeZone: .current
        )
    }

    private var quotes: [String: MidgarOfferQuote] {
        guard case .shelf(let product, let insteadOf) = campaign.deal else {
            return campaign.deal.product.map { [$0: quote($0, 1, price)] } ?? [:]
        }
        return [product: quote(product, 1, price), insteadOf: quote(insteadOf, 2, regular)]
    }

    private func quote(_ product: String, _ price: Decimal, _ display: String) -> MidgarOfferQuote {
        MidgarOfferQuote(productID: product, price: price, displayPrice: display, currencyCode: "EUR")
    }

    /// An install that uses the app often, heard from the service just now, and belongs to whatever share the campaign asks for.
    private var memory: MidgarOffersMemory {
        var memory = MidgarOffersMemory()
        memory.runs = 10
        memory.heardAt = now
        for seed in 0..<100_000 where memory.draw(for: campaign.id) >= campaign.audience.share {
            memory.seed = String(seed)
        }
        return memory
    }

    private static func noon(of day: String) -> Date? {
        try? Date("\(day)T12:00:00Z", strategy: .iso8601)
    }
}
