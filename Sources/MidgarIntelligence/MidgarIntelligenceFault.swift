import Foundation
import MidgarCore

/// The `error.hit` a failed intelligence call carries: domain `ai` and the code from the closed set that fits the error, or no code when the failure is never reported.
enum MidgarIntelligenceFault {
    /// The closed-set code for a failure of an intelligence call. Cancellation is the caller stopping, not a failure, so it has none.
    static func code(for error: any Error) -> MidgarSignal.FaultCode? {
        if error is CancellationError {
            return nil
        }
        if let urlError = error as? URLError {
            return code(for: urlError)
        }
        guard let failure = error as? MidgarIntelligenceError else {
            return .unknown
        }
        switch failure {
        case .needsCredits, .rateLimited:
            return .quota
        case .disabled, .cloudDisabled, .onDeviceUnavailable, .onDeviceRefused:
            return .refused
        case .onDeviceFailed, .onDeviceOutputRewritten:
            return .unknown
        case .cloudFailed(let http):
            return code(for: http)
        case .emptyResponse:
            return .server
        }
    }

    /// The code for a failed request: the caller has no credits or is over a limit (quota), the device is offline, the request timed out, the service declined it (refused), or the response was bad (server).
    static func code(for http: MidgarHTTPError) -> MidgarSignal.FaultCode? {
        switch http {
        case .offline:
            return .offline
        case .timeout:
            return .timeout
        case .unauthorized, .tokenUnavailable:
            return .refused
        case .paymentRequired, .rateLimited:
            return .quota
        case .notFound, .decoding, .invalidRequest:
            return .server
        case .server(let status, _, _):
            return status == MidgarModelRegion.refusalStatus ? .refused : .server
        case .cancelled:
            return nil
        }
    }

    /// The code for a failed URL session call.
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

    /// Writes one failed intelligence operation to the log and counts it once a day as `error.hit`. The message names the operation and never the prompt or the answer.
    static func report(_ error: any Error, operation: String) {
        guard let code = code(for: error) else {
            return
        }
        MidgarLog.failure(.ai, code, "intelligence: \(operation)", category: .intelligence)
    }
}
