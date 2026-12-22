import Foundation
import MidgarCore
import StoreKit

/// The `error.hit` a failed store operation carries: the domain of the operation and the code from the closed set that fits the error, or no code when the person cancelled.
enum MidgarStoreFault {
    /// The code for a failure. A cancelled request, a StoreKit `userCancelled` answer or a cancelled App Store sign-in is the person changing their mind, not a failure, so it has none. Nor has a request that never left because there was no session to sign it with: ``MidgarIdentity`` has already counted why.
    static func code(for error: any Error) -> MidgarSignal.FaultCode? {
        if error is CancellationError {
            return nil
        }
        if let urlError = error as? URLError {
            return code(for: urlError)
        }
        if let http = error as? MidgarHTTPError {
            return code(for: http)
        }
        if let storeKitError = error as? StoreKitError {
            return code(for: storeKitError)
        }
        if let purchaseError = error as? Product.PurchaseError {
            return code(for: purchaseError)
        }
        guard let store = error as? MidgarStoreError else {
            return .unknown
        }
        switch store {
        case .unknownProduct:
            return .notFound
        case .readOnly, .unsupportedPlatform:
            return .unsupported
        case .unverifiedTransaction:
            return .refused
        case .storeKit:
            return .unknown
        }
    }

    /// The code for a failed request: no connection (offline), a timeout, a declined or missing payment, a missing item, a refused request, or a server that could not answer.
    private static func code(for http: MidgarHTTPError) -> MidgarSignal.FaultCode? {
        switch http {
        case .offline:
            return .offline
        case .timeout:
            return .timeout
        case .paymentRequired:
            return .payment
        case .notFound:
            return .notFound
        case .unauthorized:
            return .denied
        case .rateLimited, .server:
            return .server
        case .decoding, .invalidRequest:
            return .unknown
        case .cancelled, .tokenUnavailable:
            return nil
        }
    }

    /// The code for a failed URL session call inside StoreKit.
    private static func code(for error: URLError) -> MidgarSignal.FaultCode? {
        switch error.code {
        case .cancelled:
            return nil
        case .timedOut:
            return .timeout
        case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed:
            return .offline
        default:
            return .unknown
        }
    }

    /// The code for a StoreKit failure: a missing product, a purchase the account is not entitled to, or no answer at all.
    private static func code(for error: StoreKitError) -> MidgarSignal.FaultCode? {
        if case .userCancelled = error {
            return nil
        }
        if case .networkError(let urlError) = error {
            return code(for: urlError)
        }
        if case .notAvailableInStorefront = error {
            return .notFound
        }
        if case .notEntitled = error {
            return .denied
        }
        return .unknown
    }

    /// The code for a purchase StoreKit refused to start: a declined payment, a product it no longer sells, or a request it could not fill.
    private static func code(for error: Product.PurchaseError) -> MidgarSignal.FaultCode? {
        if case .purchaseNotAllowed = error {
            return .payment
        }
        if case .productUnavailable = error {
            return .notFound
        }
        return .unknown
    }

    /// Writes one failed store operation to the log and counts it once a day as `error.hit`. The message names the operation, never a product id or a customer. `felt` is false for work the person did not ask for.
    static func report(_ error: any Error, domain: MidgarSignal.FaultDomain, operation: String, felt: Bool = true) {
        guard let code = code(for: error) else {
            return
        }
        MidgarLog.failure(domain, code, "commerce: \(operation)", category: .commerce, felt: felt)
    }
}
