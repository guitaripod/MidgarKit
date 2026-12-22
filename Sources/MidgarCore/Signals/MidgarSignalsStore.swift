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
        let base = directory ?? MidgarStateFile.defaultDirectory
        fileURL = base.appendingPathComponent("signals-\(MidgarStateFile.safeName(appID)).json")
    }

    /// The saved events, or none when the file is missing or unreadable. Events are re-checked on the way in, so an edited file cannot queue anything a caller could not.
    func load() -> [MidgarQueuedEvent] {
        let queued = MidgarStateFile(fileURL).load([MidgarQueuedEvent].self) ?? []
        return queued.compactMap { saved in
            MidgarSignalEvent(name: saved.event.name, props: saved.event.props).map { MidgarQueuedEvent(event: $0, claim: saved.claim) }
        }
    }

    /// Replaces the file with `events`, or removes it when there are none. Returns false when the disk refused.
    @discardableResult
    func save(_ events: [MidgarQueuedEvent]) -> Bool {
        let file = MidgarStateFile(fileURL)
        guard !events.isEmpty else {
            file.remove()
            return true
        }
        return file.save(events)
    }

    /// The file of another kind of state for the same app, next to the queue: `signals-<kind>-<app>.json`.
    func sibling(_ kind: String) -> URL {
        fileURL.deletingLastPathComponent()
            .appendingPathComponent(fileURL.lastPathComponent.replacingOccurrences(of: "signals-", with: "signals-\(kind)-"))
    }
}
