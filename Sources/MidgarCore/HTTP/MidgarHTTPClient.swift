import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The one HTTP client Midgar apps use to reach `api.midgarcorp.cc`. Requests go to `/v1/<service>/<path>`.
public final class MidgarHTTPClient: Sendable {
    private let configuration: MidgarHTTPConfiguration
    private let retryPolicy: MidgarRetryPolicy
    private let sleep: @Sendable (Duration) async throws -> Void

    /// The registry slug of the app this client speaks for.
    package var appID: String {
        configuration.appID
    }

    public convenience init(configuration: MidgarHTTPConfiguration) {
        self.init(
            configuration: configuration,
            retryPolicy: .standard,
            sleep: { try await Task.sleep(for: $0) }
        )
    }

    init(
        configuration: MidgarHTTPConfiguration,
        retryPolicy: MidgarRetryPolicy,
        sleep: @escaping @Sendable (Duration) async throws -> Void
    ) {
        self.configuration = configuration
        self.retryPolicy = retryPolicy
        self.sleep = sleep
    }

    /// Sends the request and decodes a 2xx body as `Response`.
    public func send<Response: Decodable & Sendable>(_ request: MidgarRequest) async throws(MidgarHTTPError) -> Response {
        let (data, _) = try await sendRaw(request)
        return try decode(Response.self, from: data)
    }

    /// Sends the request and returns the 2xx body and response. Non-2xx statuses still throw.
    public func sendRaw(_ request: MidgarRequest) async throws(MidgarHTTPError) -> (Data, HTTPURLResponse) {
        try await deliver(request).result.get()
    }

    /// What sending a request came to. A failure says whether the request may have reached the service all the same. It cannot have when there was no connection and none of its body was sent.
    struct Delivery: Sendable {
        let result: Result<(Data, HTTPURLResponse), MidgarHTTPError>
        let mayHaveArrived: Bool
    }

    /// ``sendRaw(_:)`` for a caller that sends the same thing again after a failure and has to know whether that is a second time.
    func deliver(_ request: MidgarRequest) async -> Delivery {
        let requestID = UUID().uuidString
        let started = ContinuousClock.now
        var mayHaveArrived = false
        do throws(MidgarHTTPError) {
            let (data, response) = try await execute(request, requestID: requestID, mayHaveArrived: &mayHaveArrived)
            emitLog(request, requestID: requestID, started: started, status: response.statusCode, outcome: "ok")
            return Delivery(result: .success((data, response)), mayHaveArrived: true)
        } catch {
            emitLog(request, requestID: requestID, started: started, status: error.httpStatus, outcome: error.logName)
            return Delivery(result: .failure(error), mayHaveArrived: mayHaveArrived)
        }
    }

    /// Runs the attempts for one request. Only retryable requests get more than one attempt, and a token the service rejects gets one more attempt with a new token whatever the method, because a rejected request was never processed. Notes in `mayHaveArrived` when one of them may have reached the service.
    private func execute(_ request: MidgarRequest, requestID: String, mayHaveArrived: inout Bool) async throws(MidgarHTTPError) -> (Data, HTTPURLResponse) {
        var urlRequest = try prepare(request, requestID: requestID)
        if await configuration.testInstall() == true {
            urlRequest.setValue("1", forHTTPHeaderField: "X-Midgar-Test")
        }
        let maximumAttempts = request.isRetryable ? retryPolicy.maximumAttempts : 1
        var attempt = 1
        var replacedRejectedToken = false
        while true {
            let (authorizedRequest, token) = try await authorized(urlRequest)
            let exchange = await transmit(authorizedRequest, preservesUnauthorizedCode: request.preservesUnauthorizedCode)
            mayHaveArrived = mayHaveArrived || exchange.mayHaveArrived
            switch exchange.result {
            case .success(let pair):
                return pair
            case .failure(let error):
                if !replacedRejectedToken, let token, await discardRejectedToken(token, after: error) {
                    replacedRejectedToken = true
                    continue
                }
                guard attempt < maximumAttempts,
                      error.isRetryable,
                      let delay = retryPolicy.delay(afterAttempt: attempt, retryAfter: exchange.retryAfter)
                else {
                    throw error
                }
                try await pause(for: delay)
                attempt += 1
            }
        }
    }

    /// Tells the configuration's invalidator that the service refused this token as expired or invalid, and reports whether the request should be sent again with whatever the provider returns next.
    private func discardRejectedToken(_ token: String, after error: MidgarHTTPError) async -> Bool {
        guard error.httpStatus == 401,
              let code = error.serverCode,
              Self.rejectedTokenCodes.contains(code),
              let invalidator = configuration.tokenInvalidator
        else {
            return false
        }
        await invalidator(token)
        return true
    }

    private static let rejectedTokenCodes: Set<String> = ["token_expired", "invalid_token"]

    /// The task behind ``socket(_:)``, already resumed.
    func socketTask(_ request: MidgarRequest) async throws(MidgarHTTPError) -> URLSessionWebSocketTask {
        var (urlRequest, _) = try await authorized(try prepare(request, requestID: UUID().uuidString))
        guard let url = urlRequest.url, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            throw .invalidRequest("The path cannot form a URL.")
        }
        parts.scheme = parts.scheme == "http" ? "ws" : "wss"
        urlRequest.url = parts.url
        if await configuration.testInstall() == true {
            urlRequest.setValue("1", forHTTPHeaderField: "X-Midgar-Test")
        }
        let task = configuration.session.webSocketTask(with: urlRequest)
        task.resume()
        return task
    }

    private struct Exchange: Sendable {
        let result: Result<(Data, HTTPURLResponse), MidgarHTTPError>
        let retryAfter: TimeInterval?
        var mayHaveArrived = true
    }

    private func transmit(_ urlRequest: URLRequest, preservesUnauthorizedCode: Bool) async -> Exchange {
        let departure = MidgarRequestDeparture()
        do {
            let (data, response) = try await configuration.session.data(for: urlRequest, delegate: departure)
            guard let http = response as? HTTPURLResponse else {
                return Exchange(result: .failure(.server(status: 0, code: nil, message: "HTTP 0")), retryAfter: nil)
            }
            guard (200...299).contains(http.statusCode) else {
                return Exchange(
                    result: .failure(MidgarHTTPError(response: http, data: data, preservesUnauthorizedCode: preservesUnauthorizedCode)),
                    retryAfter: http.midgarRetryAfter
                )
            }
            return Exchange(result: .success((data, http)), retryAfter: nil)
        } catch {
            return Exchange(result: .failure(MidgarHTTPError(transport: error)), retryAfter: nil, mayHaveArrived: departure.hasBegun || !MidgarHTTPError.isWithoutConnection(error))
        }
    }

    private func prepare(_ request: MidgarRequest, requestID: String) throws(MidgarHTTPError) -> URLRequest {
        guard let url = request.url(relativeTo: configuration.baseURL) else {
            throw .invalidRequest("The service name or path cannot form a URL.")
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = request.method.rawValue
        urlRequest.timeoutInterval = configuration.timeout
        for (name, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: name)
        }
        if let raw = request.rawBody {
            urlRequest.httpBody = raw.data
            urlRequest.setValue(raw.contentType, forHTTPHeaderField: "Content-Type")
        } else if let body = request.body {
            urlRequest.httpBody = try encode(body)
            urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        urlRequest.setValue(configuration.appID, forHTTPHeaderField: "X-App-ID")
        urlRequest.setValue(requestID, forHTTPHeaderField: "X-Midgar-Request-Id")
        urlRequest.setValue(configuration.userAgent, forHTTPHeaderField: "User-Agent")
        return urlRequest
    }

    /// Asks the token provider on every attempt, so a token refreshed between retries is used. A provider that throws fails the request instead of sending it without `Authorization`; a provider that returns nothing sends it without. Returns the token it attached.
    private func authorized(_ urlRequest: URLRequest) async throws(MidgarHTTPError) -> (URLRequest, String?) {
        guard let provider = configuration.tokenProvider else {
            return (urlRequest, nil)
        }
        let provided: String?
        do {
            provided = try await provider()
        } catch {
            throw MidgarHTTPError(tokenFailure: error)
        }
        guard let token = provided, !token.isEmpty else {
            return (urlRequest, nil)
        }
        var request = urlRequest
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return (request, token)
    }

    private func encode(_ body: any Encodable & Sendable) throws(MidgarHTTPError) -> Data {
        do {
            return try JSONEncoder().encode(body)
        } catch {
            throw .invalidRequest("The request body is not valid JSON.")
        }
    }

    private func decode<Response: Decodable>(_ type: Response.Type, from data: Data) throws(MidgarHTTPError) -> Response {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw .decoding(String(describing: error))
        }
    }

    private func pause(for delay: TimeInterval) async throws(MidgarHTTPError) {
        do {
            try await sleep(.seconds(delay))
        } catch {
            throw .cancelled
        }
    }

    /// One debug line per request: method, service, path, status, outcome, duration and request id. Never headers or bodies.
    private func emitLog(
        _ request: MidgarRequest,
        requestID: String,
        started: ContinuousClock.Instant,
        status: Int?,
        outcome: String
    ) {
        guard let logger = configuration.logger else {
            return
        }
        let elapsed = started.duration(to: .now).components
        let milliseconds = elapsed.seconds * 1_000 + elapsed.attoseconds / 1_000_000_000_000_000
        let statusText = status.map { String($0) } ?? "-"
        logger(
            "http \(request.method.rawValue) service=\(request.service) path=\(request.logPath) "
                + "status=\(statusText) outcome=\(outcome) duration=\(milliseconds)ms request=\(requestID)"
        )
    }
}
