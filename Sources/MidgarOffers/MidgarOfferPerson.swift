import Foundation

/// What the app's store knows about the person, as far as an offer needs it.
public struct MidgarOfferPerson: Sendable, Equatable {
    public var tier: MidgarOfferTier
    /// False until StoreKit was read and the ledger answered once. Not sure counts as paid: nothing is offered.
    public var isKnown: Bool
    /// The entitlements held for good.
    public var owns: Set<String>
    /// The entitlements held through a running subscription.
    public var rents: Set<String>
    /// The registry slugs of every Midgar app this person has bought something lasting in, or nil while nobody is signed in and it cannot be known.
    public var ownedApps: Set<String>?
    /// The two letters of the App Store's country.
    public var country: String?

    public init(
        tier: MidgarOfferTier,
        isKnown: Bool,
        owns: Set<String> = [],
        rents: Set<String> = [],
        ownedApps: Set<String>? = nil,
        country: String? = nil
    ) {
        self.tier = tier
        self.isKnown = isKnown
        self.owns = owns
        self.rents = rents
        self.ownedApps = ownedApps
        self.country = country
    }
}

/// A product's price as StoreKit says it for the person's own country. No price ever comes from anywhere else.
public struct MidgarOfferQuote: Sendable, Equatable {
    public let productID: String
    public let price: Decimal
    /// The price as the App Store writes it.
    public let displayPrice: String
    public let currencyCode: String?

    public init(productID: String, price: Decimal, displayPrice: String, currencyCode: String?) {
        self.productID = productID
        self.price = price
        self.displayPrice = displayPrice
        self.currencyCode = currencyCode
    }
}

/// Something that happened in the app's store.
public enum MidgarOffersShopEvent: Sendable, Equatable {
    /// What the person has changed, or is known for the first time.
    case changed
    /// The purchase sheet was asked for.
    case asked(productID: String)
    /// A purchase made in this app went through.
    case bought(productID: String)
}

/// The app's store, seen from the offers. `MidgarStore` is the one that ships.
public protocol MidgarOffersShop: Sendable {
    func offerPerson() async -> MidgarOfferPerson
    /// The prices of the products the App Store sells here, by product. A product it does not sell is missing; nil means the App Store could not be asked.
    func offerQuotes(for productIDs: Set<String>) async -> [String: MidgarOfferQuote]?
    func offerEvents() async -> AsyncStream<MidgarOffersShopEvent>
}

/// The app's store together with what people have from before it. Whoever paid for the app outright is an owner to the offers too, and while the app cannot tell, nobody is known.
struct MidgarOffersWiderShop: MidgarOffersShop {
    let store: any MidgarOffersShop
    let alsoOwns: @Sendable () async -> Set<String>?

    func offerPerson() async -> MidgarOfferPerson {
        var person = await store.offerPerson()
        guard let more = await alsoOwns() else {
            person.isKnown = false
            return person
        }
        person.owns.formUnion(more)
        if !more.isEmpty {
            person.tier = .owner
        }
        return person
    }

    func offerQuotes(for productIDs: Set<String>) async -> [String: MidgarOfferQuote]? {
        await store.offerQuotes(for: productIDs)
    }

    func offerEvents() async -> AsyncStream<MidgarOffersShopEvent> {
        await store.offerEvents()
    }
}
