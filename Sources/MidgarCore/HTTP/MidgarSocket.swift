import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// An open WebSocket to a gateway service. It keeps itself awake with a `ping` the service answers without waking up, and ends its stream when the connection is gone, with the code the service closed it with.
///
/// Nothing opens it again by itself: whoever listens decides whether that still makes sense.
public final class MidgarSocket: Sendable {
    /// How a socket ended.
    public struct End: Sendable, Equatable {
        /// The service's close code; nil when the connection broke.
        public let code: Int?
    }

    /// The longest the service hears nothing before a proxy on the way would drop the connection.
    static let heartbeat: Duration = .seconds(30)

    private let task: URLSessionWebSocketTask

    init(task: URLSessionWebSocketTask) {
        self.task = task
    }

    /// Opens a socket with a request of the caller's own, for a tool that carries another key than the apps do.
    public convenience init(_ request: URLRequest, session: URLSession = .shared) {
        let task = session.webSocketTask(with: request)
        task.resume()
        self.init(task: task)
    }

    /// What the service says, one text after another, until the socket ends. Call it once.
    ///
    /// - Parameter onOpen: Called once the service has answered for the first time, which is as soon as the line stands.
    public func texts(onOpen: @escaping @Sendable () -> Void = {}, onEnd: @escaping @Sendable (End) -> Void = { _ in }) -> AsyncStream<String> {
        AsyncStream { continuation in
            let reading = Task { [task] in
                var isOpen = false
                while !Task.isCancelled {
                    do {
                        let said = try await task.receive()
                        if !isOpen {
                            isOpen = true
                            onOpen()
                        }
                        if case .string(let text) = said, text != "pong" {
                            continuation.yield(text)
                        }
                    } catch {
                        break
                    }
                }
                let code = task.closeCode.rawValue
                onEnd(End(code: code > 0 ? code : nil))
                continuation.finish()
            }
            let beating = Task { [task] in
                repeat {
                    guard (try? await task.send(.string("ping"))) != nil else {
                        task.cancel(with: .goingAway, reason: nil)
                        return
                    }
                } while (try? await Task.sleep(for: Self.heartbeat)) != nil
            }
            continuation.onTermination = { [task] _ in
                reading.cancel()
                beating.cancel()
                task.cancel(with: .goingAway, reason: nil)
            }
        }
    }

    /// Says something to the service. It is lost when the connection just broke, so only what may be lost belongs here.
    public func say(_ text: String) {
        Task { [task] in
            try? await task.send(.string(text))
        }
    }

    public func close() {
        task.cancel(with: .goingAway, reason: nil)
    }
}

extension MidgarHTTPClient {
    /// Opens a WebSocket on a route that speaks it, with the headers and the token every request carries. It returns before the service answered; one it turns away ends at once.
    public func socket(_ request: MidgarRequest) async throws(MidgarHTTPError) -> MidgarSocket {
        MidgarSocket(task: try await socketTask(request))
    }
}
