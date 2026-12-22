import MidgarCommerce
import StoreKit
import SwiftUI

@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
extension View {
    /// Makes the purchases of every StoreKit view below this one (`SubscriptionStoreView`, `StoreView`, `ProductView`) belong to `store`.
    ///
    /// The view still runs the purchase sheet, anchors it to its own scene or window (which is what visionOS needs) and handles upgrades and offers. This modifier adds what the money path needs: the start of a checkout counted through `.onInAppPurchaseStart`, the Midgar ID as `appAccountToken` through `.inAppPurchaseOptions`, and the result handed to ``MidgarStore/complete(_:of:)`` through `.onInAppPurchaseCompletion`, so verification, the report queue, finish, the signals and the entitlements are the same as for ``MidgarStore/purchase(_:)``. A completion action also replaces StoreKit's default failure alert, so a failed purchase arrives as ``MidgarPaywallEvent/failed(message:)``.
    ///
    /// Why not `\.purchase`: that environment action is for custom buttons, not for the purchase buttons inside `SubscriptionStoreView`.
    public func midgarPurchases(
        store: MidgarStore,
        onEvent: @escaping @MainActor (MidgarPaywallEvent) -> Void
    ) -> some View {
        onInAppPurchaseStart { product in
            await store.noteCheckoutStarted(product.id)
        }
        .inAppPurchaseOptions { _ in
            await store.purchaseOptions()
        }
        .onInAppPurchaseCompletion { product, result in
            onEvent(await Self.event(for: result, of: product.id, in: store))
        }
    }

    private static func event(
        for result: Result<Product.PurchaseResult, any Error>,
        of productID: String,
        in store: MidgarStore
    ) async -> MidgarPaywallEvent {
        do {
            return .event(for: .success(try await store.complete(result, of: productID)), productID: productID)
        } catch {
            return .event(for: .failure(error), productID: productID)
        }
    }
}
