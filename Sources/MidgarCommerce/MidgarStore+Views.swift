import Foundation
import MidgarCore
import StoreKit

/// What makes the store own the purchases a StoreKit view runs (`SubscriptionStoreView`, `StoreView`, `ProductView`). MidgarCommerceUI's `midgarPurchases(store:onEvent:)` makes all three calls.
extension MidgarStore {
    /// The purchase options a StoreKit view must use so its purchases carry the Midgar ID as `appAccountToken`. Pass them from `.inAppPurchaseOptions`. Empty when the identity cannot answer right now: a payment never waits on our backend, and the ledger binds the transaction to the ID later.
    public func purchaseOptions() async -> Set<Product.PurchaseOption> {
        guard let token = await accountToken() else {
            return []
        }
        return [.appAccountToken(token)]
    }

    /// Counts that someone pressed a StoreKit view's buy button. Call it from `.onInAppPurchaseStart`. A product this store does not sell is not counted.
    public func noteCheckoutStarted(_ productID: String) async {
        guard handles(productID) else {
            return
        }
        await signal(.paywallCheckout(outcome: .started, product: productID))
        tellOffers(.asked(productID: productID))
    }

    /// Takes what a StoreKit view's purchase of `productID` came to through the same money path as ``purchase(_:)``: verification, the on-disk report queue, finish, the signals, the events and the entitlements. Call it from `.onInAppPurchaseCompletion`. A product that is not one of the store's configured products throws ``MidgarStoreError/unknownProduct(_:)``.
    public func complete(_ result: Result<Product.PurchaseResult, any Error>, of productID: String) async throws -> MidgarPurchaseResult {
        try requireSold(productID)
        return try await finishCheckout(of: productID) {
            try LiveStoreKit.map(try result.get())
        }.result
    }
}
