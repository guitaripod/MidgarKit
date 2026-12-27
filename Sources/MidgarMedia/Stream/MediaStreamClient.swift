#if !canImport(FoundationNetworking)
import Foundation

/// Sends a request and says what comes back as it comes. A service that does not stream and answers with one plain
/// document is read as one that finished or failed at once, so whoever watches has one path for both.
public final class MediaStreamClient: NSObject, Sendable {
    /// How long there may be silence. The service says something at least every fifteen seconds while it works.
    private let silence: TimeInterval
    private let configuration: URLSessionConfiguration

    public init(silence: TimeInterval = 90, configuration: URLSessionConfiguration = .ephemeral) {
        self.silence = silence
        self.configuration = configuration
        super.init()
    }

    /// Everything said about `request`, ending after the last word. Stopping to listen closes the connection.
    public func updates(for request: URLRequest) -> AsyncThrowingStream<MediaStreamUpdate, any Error> {
        AsyncThrowingStream { feed in
            var request = request
            request.timeoutInterval = silence
            request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
            let session = URLSession(configuration: configuration, delegate: MediaStreamReader(feed), delegateQueue: nil)
            let task = session.dataTask(with: request)
            feed.onTermination = { _ in
                task.cancel()
                session.finishTasksAndInvalidate()
            }
            task.resume()
        }
    }
}

/// Follows one connection. The session calls it on one queue, one call after another, and nobody else has it.
private final class MediaStreamReader: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let feed: AsyncThrowingStream<MediaStreamUpdate, any Error>.Continuation
    private var parser = MediaStreamParser()
    private var status = 0
    private var isStream = false
    private var hasEnded = false
    private var document = Data()

    init(_ feed: AsyncThrowingStream<MediaStreamUpdate, any Error>.Continuation) { self.feed = feed }

    func urlSession(
        _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        let http = response as? HTTPURLResponse
        status = http?.statusCode ?? 0
        isStream = status == 200 && (http?.mimeType ?? "") == "text/event-stream"
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard isStream else { return document.append(data) }
        for update in parser.read(data).compactMap(MediaStreamUpdate.init) where !hasEnded {
            say(update)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        guard !hasEnded else { return }
        if let error { return feed.finish(throwing: error) }
        guard !isStream else { return feed.finish(throwing: URLError(.networkConnectionLost)) }
        say((200..<300).contains(status) ? .finished(document) : .failed(status: status, body: document))
    }

    private func say(_ update: MediaStreamUpdate) {
        feed.yield(update)
        guard update.isLast else { return }
        hasEnded = true
        feed.finish()
    }
}
#endif
