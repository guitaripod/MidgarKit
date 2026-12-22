import Foundation
import MidgarCore
import StoreKit

/// A checkout from the tap on a buy button to how it ended, whoever shows the purchase sheet. Each one is counted here as `paywall.checkout`, once when it starts and once by its outcome, and a completed one as `paywall.purchase`, so an app never counts its own.
extension MidgarStore {
    /// Buys a configured product through a purchase sheet the caller shows, such as SwiftUI's `\.purchase` action, which confirms in the view's own scene (what visionOS needs). `sheet` gets the options to buy with, the Midgar ID as `appAccountToken`, and returns StoreKit's answer. Everything else is as in ``purchase(_:)``.
    public func purchase(
        _ productID: String,
        showing sheet: @MainActor (Set<Product.PurchaseOption>) async throws -> Product.PurchaseResult
    ) async throws -> MidgarPurchaseResult {
        try await checkout(productID) {
            let options = await purchaseOptions()
            return try LiveStoreKit.map(try await sheet(options))
        }.result
    }

    /// Runs one checkout: it starts, `ask` asks StoreKit, and the answer is settled.
    func checkout(_ productID: String, _ ask: () async throws -> StorePurchaseOutcome) async throws -> MidgarReceiptResult {
        try requireSold(productID)
        await noteCheckoutStarted(productID)
        return try await finishCheckout(of: productID, ask)
    }

    /// The end of a checkout: takes StoreKit's answer through the money path and counts what became of it. StoreKit throws some cancels instead of answering them; they end as `cancelled` like the others. A real failure is reported as a fault and thrown.
    func finishCheckout(of productID: String, _ ask: () async throws -> StorePurchaseOutcome) async throws -> MidgarReceiptResult {
        do {
            let ended = try await settle(try await ask(), of: productID)
            await signal(.paywallCheckout(outcome: ended.outcome, product: productID))
            return ended
        } catch where MidgarStoreFault.code(for: error) == nil {
            await signal(.paywallCheckout(outcome: .cancelled, product: productID))
            return .cancelled
        } catch {
            await signal(.paywallCheckout(outcome: .failed, product: productID))
            MidgarStoreFault.report(error, domain: .purchase, operation: "purchase failed")
            throw error as? MidgarStoreError ?? MidgarStoreError.storeKit(String(describing: error))
        }
    }

    /// Does what StoreKit's answer asks for: a purchase that needs approval is waited for by its product, and a transaction is verified, queued for the ledger, finished and granted.
    private func settle(_ outcome: StorePurchaseOutcome, of productID: String) async throws -> MidgarReceiptResult {
        switch outcome {
        case .pending:
            log("commerce: purchase of \(productID) is pending approval")
            expectPurchase(of: productID, for: Self.approvalLifetime)
            return .pending
        case .userCancelled:
            return .cancelled
        case .success(let verification):
            try await handle(verification, origin: .purchase)
            guard case .verified(let transaction) = verification else {
                throw MidgarStoreError.unverifiedTransaction(productID: productID)
            }
            return .purchased(MidgarPurchaseReceipt(transaction))
        }
    }

    /// Throws unless this store sells the product.
    func requireSold(_ productID: String) throws {
        try requirePurchases()
        guard handledProducts.contains(productID) else {
            throw MidgarStoreError.unknownProduct(productID)
        }
    }
}

extension MidgarReceiptResult {
    /// The same result without the receipt.
    var result: MidgarPurchaseResult {
        switch self {
        case .purchased: .purchased
        case .pending: .pending
        case .cancelled: .cancelled
        }
    }

    /// How the checkout ended, as `paywall.checkout` counts it.
    var outcome: MidgarSignal.Outcome {
        switch self {
        case .purchased: .purchased
        case .pending: .pending
        case .cancelled: .cancelled
        }
    }
}
