import Foundation
import MidgarCore
import MidgarOffers

/// What the store needs to know about the app. Product ids and entitlement names come from the app (later generated from the registry's `[commerce]` table); the code holds no prices and no product decisions.
public struct MidgarStoreConfiguration: Sendable {
    /// How much of the purchase path this app hands to MidgarCommerce.
    public enum Mode: Sendable, Equatable {
        /// MidgarCommerce owns purchase, restore and finish, and listens to `Transaction.updates`. Registry engine `storekit2`.
        case purchases
        /// MidgarCommerce only reads the ledger's entitlements and touches no transaction, because another system owns the purchase path.
        case readOnly
    }

    /// The registry slug. Names the persisted file, is the `X-App-ID` of the HTTP client, and is the `app` of the ledger entries this app honours (the ledger names an entry's app by the registry slug of its bundle id).
    public let appID: String
    /// Every product this app was built to sell. MidgarCommerce also handles the ones named by the rules of ``MidgarShelf``, which can appear without a new version of the app (``handles(_:)``). A transaction for any other product is left alone, unfinished and unreported, because another system (AICredits) owns it.
    public let productIDs: [String]
    /// Product id to entitlement name. Products without an entry are bought and reported but grant nothing on this device.
    public let entitlementsByProduct: [String: String]
    public let mode: Mode
    /// Entitlement names the ledger may grant here from another app's purchase. Empty by default: the ledger answers for every app of the Midgar ID, and a purchase in one app grants nothing in another unless the name is listed here. No app lists one since D29 dropped the Midgar Pass; cross-app access is the founder's decision, so do not fill it from code.
    public let crossAppEntitlements: Set<String>
    /// Where the queue and the ledger cache live. Defaults to `<Application Support>/Midgar`.
    public let directory: URL?

    public init(
        appID: String,
        productIDs: [String],
        entitlementsByProduct: [String: String],
        mode: Mode = .purchases,
        crossAppEntitlements: Set<String> = [],
        directory: URL? = nil
    ) {
        self.appID = appID
        self.productIDs = productIDs
        self.entitlementsByProduct = entitlementsByProduct
        self.mode = mode
        self.crossAppEntitlements = crossAppEntitlements
        self.directory = directory
    }

    /// Whether this app sells the product: it was built with it, or it is a shelf or a gift of something this app sells.
    public func handles(_ productID: String) -> Bool {
        productIDs.contains(productID) || shelved(productID) != nil || gifted(productID) != nil
    }

    /// What owning the product unlocks here, or nil when it grants nothing on this device. A gift unlocks nothing for the one who buys it.
    public func entitlement(of productID: String) -> String? {
        entitlementsByProduct[productID] ?? shelved(productID)
    }

    private func shelved(_ productID: String) -> String? {
        MidgarShelf.entitlement(of: productID).flatMap(known)
    }

    private func gifted(_ productID: String) -> String? {
        MidgarShelf.gift(of: productID).flatMap(known)
    }

    /// An entitlement counts only when one of the app's own products unlocks it, so no product name can invent one.
    private func known(_ entitlement: String) -> String? {
        entitlementsByProduct.values.contains(entitlement) ? entitlement : nil
    }
}

/// The one thing the store asks of the identity: the Midgar ID for `appAccountToken`. ``MidgarIdentity`` is the production conformance.
public protocol MidgarStoreIdentity: Sendable {
    var midgarId: String { get async throws }
}

extension MidgarIdentity: MidgarStoreIdentity {}
