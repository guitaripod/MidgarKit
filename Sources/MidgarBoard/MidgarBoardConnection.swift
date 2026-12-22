import Foundation
#if canImport(Network)
import Network
#endif

/// Whether the device has a connection and of what kind, watched from the first time the board asks for as long as the app runs.
///
/// Unchecked because the monitor reports on its own queue; everything it changes is behind the lock.
final class MidgarBoardConnection: @unchecked Sendable {
    static let shared = MidgarBoardConnection()

    private let lock = NSLock()
    private var isSatisfied = true
    private var name: String?
    private var listeners: [UUID: AsyncStream<Void>.Continuation] = [:]
    #if canImport(Network)
    private let monitor = NWPathMonitor()
    #endif

    init() {
        #if canImport(Network)
        monitor.pathUpdateHandler = { [weak self] path in
            self?.note(isSatisfied: path.status == .satisfied, name: Self.name(of: path))
        }
        monitor.start(queue: DispatchQueue(label: "midgar.board.connection", qos: .utility))
        #endif
    }

    /// Whether requests have a way out. True until the device says otherwise.
    var isOnline: Bool {
        lock.withLock { isSatisfied }
    }

    /// `wifi`, `cellular`, `wired`, `other` or `offline`, with `-low-data` where the person asked apps to save data; nil until the device said.
    var kind: String? {
        lock.withLock { name }
    }

    /// Yields each time a connection comes back.
    func returns() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let id = UUID()
            lock.withLock { listeners[id] = continuation }
            continuation.onTermination = { [weak self] _ in
                guard let self else {
                    return
                }
                lock.withLock { _ = listeners.removeValue(forKey: id) }
            }
        }
    }

    func note(isSatisfied: Bool, name: String?) {
        let woken = lock.withLock { () -> [AsyncStream<Void>.Continuation] in
            let isBack = isSatisfied && !self.isSatisfied
            self.isSatisfied = isSatisfied
            self.name = name
            return isBack ? Array(listeners.values) : []
        }
        for listener in woken {
            listener.yield()
        }
    }

    #if canImport(Network)
    private static func name(of path: NWPath) -> String {
        guard path.status == .satisfied else {
            return "offline"
        }
        let kinds: [(NWInterface.InterfaceType, String)] = [(.wifi, "wifi"), (.cellular, "cellular"), (.wiredEthernet, "wired")]
        let kind = kinds.first { path.usesInterfaceType($0.0) }?.1 ?? "other"
        return path.isConstrained ? "\(kind)-low-data" : kind
    }
    #endif
}
