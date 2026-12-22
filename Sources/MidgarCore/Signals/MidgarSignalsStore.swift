import Foundation

/// An event waiting to be sent, with the ledger entry that says which day, week or month it counts in when an install sends it once per period. The file keeps the event as it goes on the wire with the entry beside it, so a queue left by an older MidgarKit reads as events with no entry.
struct MidgarQueuedEvent: Codable, Sendable, Equatable {
    let event: MidgarSignalEvent
    let claim: MidgarSignalClaim?

    private enum CodingKeys: String, CodingKey {
        case claim
    }

    init(event: MidgarSignalEvent, claim: MidgarSignalClaim? = nil) {
        self.event = event
        self.claim = claim
    }

    init(from decoder: Decoder) throws {
        event = try MidgarSignalEvent(from: decoder)
        claim = try decoder.container(keyedBy: CodingKeys.self).decodeIfPresent(MidgarSignalClaim.self, forKey: .claim)
    }

    func encode(to encoder: Encoder) throws {
        try event.encode(to: encoder)
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(claim, forKey: .claim)
    }
}

/// The unsent events on disk, `<directory>/signals-<app>.json`, so they survive a relaunch.
struct MidgarSignalsStore: Sendable {
    let fileURL: URL

    init(directory: URL?, appID: String) {
        let base = directory ?? Self.defaultDirectory
        fileURL = base.appendingPathComponent("signals-\(Self.safeName(appID)).json")
    }

    static var defaultDirectory: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support.appendingPathComponent("Midgar", isDirectory: true)
    }

    /// The saved events, or none when the file is missing or unreadable. Events are re-checked on the way in, so an edited file cannot queue anything a caller could not.
    func load() -> [MidgarQueuedEvent] {
        guard let data = try? Data(contentsOf: fileURL),
              let queued = try? JSONDecoder().decode([MidgarQueuedEvent].self, from: data)
        else {
            return []
        }
        return queued.compactMap { saved in
            MidgarSignalEvent(name: saved.event.name, props: saved.event.props).map { MidgarQueuedEvent(event: $0, claim: saved.claim) }
        }
    }

    /// Replaces the file with `events`, or removes it when there are none. A disk that refuses only costs the events a relaunch would have restored.
    func save(_ events: [MidgarQueuedEvent]) {
        guard !events.isEmpty else {
            try? FileManager.default.removeItem(at: fileURL)
            return
        }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(events).write(to: fileURL, options: .atomic)
        } catch {
            return
        }
    }

    /// The file of another kind of state for the same app, next to the queue: `signals-<kind>-<app>.json`.
    func sibling(_ kind: String) -> URL {
        fileURL.deletingLastPathComponent()
            .appendingPathComponent(fileURL.lastPathComponent.replacingOccurrences(of: "signals-", with: "signals-\(kind)-"))
    }

    /// Keeps an app id from escaping the directory.
    private static func safeName(_ appID: String) -> String {
        String(appID.map { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") ? $0 : "_" })
    }
}
