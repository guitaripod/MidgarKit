import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Follows one request to tell whether any of its body left the device. The callback comes on the session's queue; the lock guards the one field, which is what makes the unchecked conformance sound.
final class MidgarRequestDeparture: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var begun = false

    var hasBegun: Bool {
        lock.withLock { begun }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        lock.withLock { begun = true }
    }
}
