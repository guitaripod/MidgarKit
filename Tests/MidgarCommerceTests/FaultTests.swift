import Foundation
import MidgarCore
import StoreKit
import Testing
@testable import MidgarCommerce

@Suite struct FaultTests {
    @Test func connectivityMapsToOfflineAndTimeout() {
        #expect(MidgarStoreFault.code(for: MidgarHTTPError.offline) == .offline)
        #expect(MidgarStoreFault.code(for: URLError(.notConnectedToInternet)) == .offline)
        #expect(MidgarStoreFault.code(for: StoreKitError.networkError(URLError(.networkConnectionLost))) == .offline)
        #expect(MidgarStoreFault.code(for: MidgarHTTPError.timeout) == .timeout)
        #expect(MidgarStoreFault.code(for: URLError(.timedOut)) == .timeout)
        #expect(MidgarStoreFault.code(for: StoreKitError.networkError(URLError(.timedOut))) == .timeout)
    }

    @Test func aDeclinedPaymentMapsToPayment() {
        #expect(MidgarStoreFault.code(for: Product.PurchaseError.purchaseNotAllowed) == .payment)
        #expect(MidgarStoreFault.code(for: MidgarHTTPError.paymentRequired(code: nil)) == .payment)
    }

    @Test func aMissingItemMapsToNotFound() {
        #expect(MidgarStoreFault.code(for: MidgarStoreError.unknownProduct(Products.pro)) == .notFound)
        #expect(MidgarStoreFault.code(for: StoreKitError.notAvailableInStorefront) == .notFound)
        #expect(MidgarStoreFault.code(for: Product.PurchaseError.productUnavailable) == .notFound)
        #expect(MidgarStoreFault.code(for: MidgarHTTPError.notFound(code: nil)) == .notFound)
    }

    @Test func aRefusedOrServerSideFailureMapsByItsCause() {
        #expect(MidgarStoreFault.code(for: MidgarStoreError.unverifiedTransaction(productID: Products.pro)) == .refused)
        #expect(MidgarStoreFault.code(for: MidgarHTTPError.unauthorized(code: nil)) == .denied)
        #expect(MidgarStoreFault.code(for: MidgarHTTPError.server(status: 500, code: nil, message: "boom")) == .server)
        #expect(MidgarStoreFault.code(for: MidgarStoreError.storeKit("boom")) == .unknown)
    }

    @Test func cancelledPurchasesAndSignInsAreNeverFaults() {
        #expect(MidgarStoreFault.code(for: CancellationError()) == nil)
        #expect(MidgarStoreFault.code(for: URLError(.cancelled)) == nil)
        #expect(MidgarStoreFault.code(for: MidgarHTTPError.cancelled) == nil)
        #expect(MidgarStoreFault.code(for: StoreKitError.userCancelled) == nil)
    }
}
