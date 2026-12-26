import Foundation

/// The App Store environment that signed a transaction. `xcode` covers StoreKit testing in Xcode and `SKTestSession`, whose transactions the ledger cannot verify.
enum StoreEnvironment: String, Sendable, Equatable {
    case production
    case sandbox
    case xcode
}

/// Whether the account owns the purchase or has it through Family Sharing.
enum StoreOwnership: Sendable, Equatable {
    case purchased
    case familyShared
}

/// The product types StoreKit sells.
enum StoreProductKind: Sendable, Equatable {
    case consumable
    case nonConsumable
    case nonRenewingSubscription
    case autoRenewableSubscription
}

/// What the store logic reads from one StoreKit transaction, with the action that finishes it. The live adapter fills it from `Transaction`, the unit tests from fakes.
struct StoreTransaction: Sendable {
    let id: UInt64
    let originalID: UInt64
    let productID: String
    let kind: StoreProductKind
    let purchaseDate: Date
    let expirationDate: Date?
    let revocationDate: Date?
    let isUpgraded: Bool
    let ownership: StoreOwnership
    let appAccountToken: UUID?
    let environment: StoreEnvironment
    let jws: String
    let finish: @Sendable () async -> Void
    /// True while the transaction is a free introductory period, which makes the install a trial and not a payer.
    var isTrial = false
}

/// Whether one of the account's own running subscriptions will renew, and when it began.
struct StoreRenewal: Sendable, Equatable {
    let originalID: UInt64
    let productID: String
    let willAutoRenew: Bool
    let startedAt: Date
}

/// A transaction together with StoreKit's verdict on its signature.
enum StoreVerification: Sendable {
    case verified(StoreTransaction)
    case unverified(StoreTransaction, reason: String)
}

/// What a purchase call came back with.
enum StorePurchaseOutcome: Sendable {
    case success(StoreVerification)
    case pending
    case userCancelled
}

/// A product as the paywall shows it. Prices come from StoreKit, never from code.
public struct StoreProduct: Sendable, Equatable, Identifiable {
    public let id: String
    public let displayName: String
    public let description: String
    public let displayPrice: String
    /// StoreKit's `Product.price`: the numeric price in the storefront's currency, for arithmetic. Zero when the product was built without a price. `displayPrice` is the formatted string the customer sees.
    public let price: Decimal
    /// StoreKit's `Product.isFamilyShareable`: whether the customer can share this purchase with their Family Sharing group.
    public let isFamilyShareable: Bool
    /// The ISO 4217 code of the storefront's currency (`USD`, `EUR`), from `Product.priceFormatStyle.currencyCode`. Nil when the product was built without one.
    public let currencyCode: String?
    /// The storefront's locale for prices, from `Product.priceFormatStyle.locale`: what to format amounts derived from `price` in, so they read like `displayPrice` does. Nil when the product was built without one.
    public let priceLocale: Locale?

    /// Builds a product from the fields StoreKit reports. The price, Family Sharing, currency and price locale fields default to the values of a product StoreKit did not price, so existing callers keep compiling.
    public init(
        id: String,
        displayName: String,
        description: String,
        displayPrice: String,
        price: Decimal = 0,
        isFamilyShareable: Bool = false,
        currencyCode: String? = nil,
        priceLocale: Locale? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.description = description
        self.displayPrice = displayPrice
        self.price = price
        self.isFamilyShareable = isFamilyShareable
        self.currencyCode = currencyCode
        self.priceLocale = priceLocale
    }
}

/// The window or scene a purchase confirms in (`UIScene` on iOS and visionOS, `NSWindow` on macOS), carried through the seam without naming a UI framework. The anchor is a main-actor object that is only created on the main actor by the public `purchase(_:confirmIn:)` calls and only read by `LiveStoreKit` on the main actor, which is what makes the unchecked conformance sound.
struct StoreConfirmation: @unchecked Sendable {
    let anchor: AnyObject
}

/// The StoreKit calls `MidgarStore` makes, so its logic runs against fakes in unit tests and against `LiveStoreKit` in the app.
protocol MidgarStoreKit: Sendable {
    func products(for ids: [String]) async throws -> [StoreProduct]
    func purchase(productID: String, appAccountToken: UUID?, confirmation: StoreConfirmation?) async throws -> StorePurchaseOutcome
    func updates() -> AsyncStream<StoreVerification>
    func purchaseIntents() -> AsyncStream<String>
    func currentEntitlements() async -> [StoreVerification]
    func sync() async throws
    func appEnvironment() async -> StoreEnvironment?
    func renewals() async -> [StoreRenewal]
    func storefrontCountry() async -> String?
}

extension MidgarStoreKit {
    /// A seam that knows nothing about the App Store's country says so.
    func storefrontCountry() async -> String? {
        nil
    }

    /// A seam that knows nothing about renewals reports none.
    func renewals() async -> [StoreRenewal] {
        []
    }
}
