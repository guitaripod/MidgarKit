import Foundation

/// The screens of one run, oldest first, when the last was marked, and when the run began. A file from before runs were stamped has no `started`.
struct MidgarTrailSnapshot: Sendable, Equatable, Codable {
    var screens: [String]
    var at: Date
    var started: Date?
}

/// The last twenty screens a person passed through, kept so a crash report can say where it happened.
///
/// An app marks a screen or an action by an id from its own list in the registry (`[lifestream] screens`), for example `MidgarTrail.mark("player")`. The trail stays on the device: it is read only when the system reports a crash of the run it belongs to, and then travels inside that one crash card, where the server reads any id outside the app's list as `other`. Nothing is kept while usage counts are off.
public enum MidgarTrail {
    static let capacity = 20

    /// Notes that the person reached a screen or did an action. `screen` is a lowercase id of at most 40 letters, digits and underscores; anything else is ignored.
    public static func mark(_ screen: String) {
        guard isScreenID(screen) else {
            return
        }
        guard MidgarSignals.isEnabled else {
            MidgarTrailStore.shared.clear()
            return
        }
        MidgarTrailStore.shared.mark(screen, at: Date())
    }

    /// The trail of the run before this one, as it stood when that run ended, or nil when it left none.
    static func previousRun() -> MidgarTrailSnapshot? {
        MidgarTrailStore.shared.previous
    }

    /// Stamps the file with this run's start, so a crash report read in a later launch can tell this run's trail from an older one even when this run marks nothing. Signals call it at every app launch; nothing is written while usage counts are off.
    static func beginRun() {
        guard MidgarSignals.isEnabled else {
            MidgarTrailStore.shared.clear()
            return
        }
        MidgarTrailStore.shared.begin()
    }

    /// Whether the text is a screen id: a lowercase letter, then lowercase letters, digits and underscores, at most 40 bytes in all. Checked byte by byte, because a mark runs on the main thread each time a screen comes on and a regular expression would be compiled every time.
    static func isScreenID(_ text: String) -> Bool {
        let bytes = text.utf8
        guard let first = bytes.first, bytes.count <= 40, isLowercaseLetter(first) else {
            return false
        }
        return bytes.allSatisfy { isLowercaseLetter($0) || (48...57).contains($0) || $0 == 95 }
    }

    private static func isLowercaseLetter(_ byte: UInt8) -> Bool {
        (97...122).contains(byte)
    }
}

/// The trail's ring and its file. The file holds the current run's trail and is rewritten on every mark, off the caller's thread, so a crash leaves the last screens behind for the next launch to read. The lock guards the ring, which is what makes the unchecked conformance sound.
final class MidgarTrailStore: @unchecked Sendable {
    static let shared = MidgarTrailStore(fileURL: MidgarSignalsStore.defaultDirectory.appendingPathComponent("trail.json"))

    private let fileURL: URL
    private let lock = NSLock()
    private let writer = DispatchQueue(label: "cc.midgarcorp.trail", qos: .utility)
    private var ring: [String] = []
    private var lastMark: Date?
    private let loaded: MidgarTrailSnapshot?
    private let started: Date

    /// Reads what the last run left in the file before this run writes to it.
    init(fileURL: URL, started: Date = Date()) {
        self.fileURL = fileURL
        self.started = started
        loaded = (try? Data(contentsOf: fileURL)).flatMap { try? JSONDecoder().decode(MidgarTrailSnapshot.self, from: $0) }
    }

    var previous: MidgarTrailSnapshot? {
        loaded
    }

    var current: [String] {
        lock.withLock { ring }
    }

    func mark(_ screen: String, at moment: Date) {
        let snapshot = lock.withLock {
            ring.append(screen)
            if ring.count > MidgarTrail.capacity {
                ring.removeFirst(ring.count - MidgarTrail.capacity)
            }
            lastMark = moment
            return MidgarTrailSnapshot(screens: ring, at: moment, started: started)
        }
        write(snapshot)
    }

    /// Writes this run's trail as it stands, stamped with the run's start, so the file no longer holds an older run's screens.
    func begin() {
        let snapshot = lock.withLock {
            MidgarTrailSnapshot(screens: ring, at: lastMark ?? started, started: started)
        }
        write(snapshot)
    }

    private func write(_ snapshot: MidgarTrailSnapshot) {
        let url = fileURL
        writer.async {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? JSONEncoder().encode(snapshot).write(to: url, options: .atomic)
        }
    }

    /// Forgets this run's trail and removes the file.
    func clear() {
        lock.withLock { ring.removeAll() }
        let url = fileURL
        writer.async {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Waits for the writes queued so far. Tests use it to read the file.
    func waitForWrites() {
        writer.sync {}
    }
}
