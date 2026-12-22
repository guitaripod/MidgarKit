import Foundation

/// A small file of state that has to outlive the process: what waits to be sent, what was counted already, a choice the person made.
///
/// An Apple TV app may write only to its caches, which the system empties when it needs the room, and to `UserDefaults`, which it keeps and which may hold 500 KB. A file in Application Support is refused there without a word, so state that belongs there lives in `UserDefaults` on tvOS, under the file's path below Application Support, and in the caches only when it is larger than ``largestDefault``. On every other platform it is the file.
package struct MidgarStateFile: Sendable {
    /// Where state goes whose file the system refuses.
    private struct StandIn: Sendable {
        let key: String
        let suite: String?
        let overflow: URL

        var defaults: UserDefaults {
            suite.flatMap { UserDefaults(suiteName: $0) } ?? .standard
        }
    }

    /// The most bytes of one state that `UserDefaults` takes. MidgarKit keeps about ten of them, which leaves the app room below the 500 KB.
    static let largestDefault = 32 * 1024

    package let url: URL
    private let standIn: StandIn?

    package init(_ url: URL) {
        #if os(tvOS)
        self.init(url, refusing: Self.applicationSupport, caches: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory)
        #else
        self.url = url
        standIn = nil
        #endif
    }

    /// - Parameters:
    ///   - refused: The directory nothing can be written to. A file elsewhere stays a file.
    ///   - caches: Where state too large for `UserDefaults` goes.
    ///   - suite: The defaults to use; the app's own when nil. Tests pass theirs.
    init(_ url: URL, refusing refused: URL, caches: URL, suite: String? = nil) {
        self.url = url
        standIn = Self.path(of: url, below: refused).map { StandIn(key: $0, suite: suite, overflow: caches.appendingPathComponent($0)) }
    }

    /// `<Application Support>/Midgar`, where MidgarKit keeps its state unless the app names another place.
    package static var defaultDirectory: URL {
        applicationSupport.appendingPathComponent("Midgar", isDirectory: true)
    }

    /// An app id as part of a file name: whatever is not an ASCII letter, a digit, `-` or `_` becomes `_`, so it cannot leave the directory.
    package static func safeName(_ appID: String) -> String {
        String(appID.map { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") ? $0 : "_" })
    }

    /// The state, or nil when there is none or it cannot be read.
    package func read() -> Data? {
        guard let standIn else {
            return try? Data(contentsOf: url)
        }
        return standIn.defaults.data(forKey: standIn.key) ?? (try? Data(contentsOf: standIn.overflow))
    }

    /// Replaces the state. Returns false when the disk refused, and what was there stays.
    @discardableResult
    package func write(_ data: Data) -> Bool {
        guard let standIn else {
            return Self.replace(url, with: data)
        }
        guard data.count <= Self.largestDefault else {
            guard Self.replace(standIn.overflow, with: data) else {
                return false
            }
            standIn.defaults.removeObject(forKey: standIn.key)
            return true
        }
        standIn.defaults.set(data, forKey: standIn.key)
        try? FileManager.default.removeItem(at: standIn.overflow)
        return true
    }

    package func remove() {
        guard let standIn else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        standIn.defaults.removeObject(forKey: standIn.key)
        try? FileManager.default.removeItem(at: standIn.overflow)
    }

    /// The decoded state, or nil when there is none or it is not of this type.
    package func load<State: Decodable>(_ type: State.Type = State.self, decoder: JSONDecoder = JSONDecoder()) -> State? {
        read().flatMap { try? decoder.decode(type, from: $0) }
    }

    /// Encodes the state and replaces what was there. Returns false when either failed.
    @discardableResult
    package func save(_ state: some Encodable, encoder: JSONEncoder = JSONEncoder()) -> Bool {
        (try? encoder.encode(state)).map(write) ?? false
    }

    private static var applicationSupport: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
    }

    private static func replace(_ url: URL, with data: Data) -> Bool {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    /// The path of a file below a directory, or nil when it is not in there.
    private static func path(of url: URL, below directory: URL) -> String? {
        let parts = url.standardizedFileURL.pathComponents
        let base = directory.standardizedFileURL.pathComponents
        guard parts.count > base.count, parts.starts(with: base) else {
            return nil
        }
        return parts.dropFirst(base.count).joined(separator: "/")
    }
}
