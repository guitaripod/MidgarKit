import Foundation

/// An event the server has not acknowledged, with the ledger entry that says which day, week or month it counts in when an install sends it once per period, and the batch it went out in. The file keeps the event as it goes on the wire with the other two beside it.
struct MidgarQueuedEvent: Codable, Sendable, Equatable {
    /// Where an event stands with the server.
    enum Delivery: Hashable, Sendable {
        /// Not sent, or certain not to have arrived. It goes out in a new batch.
        case waiting
        /// Sent in the batch of that number and not answered, so the server may have counted it: it goes out again in the same batch or not at all.
        case sent(batch: String)
        /// Left by a MidgarKit from before batches had numbers, which may have sent it. It goes out without one, and the server recognises it by its content.
        case unnumbered

        var number: String? {
            if case .sent(let batch) = self {
                return batch
            }
            return nil
        }
    }

    let event: MidgarSignalEvent
    let claim: MidgarSignalClaim?
    let delivery: Delivery

    private enum CodingKeys: String, CodingKey {
        case claim, batch
    }

    init(event: MidgarSignalEvent, claim: MidgarSignalClaim? = nil, delivery: Delivery = .waiting) {
        self.event = event
        self.claim = claim
        self.delivery = delivery
    }

    /// The same event at another stage of its delivery.
    func moved(to delivery: Delivery) -> MidgarQueuedEvent {
        MidgarQueuedEvent(event: event, claim: claim, delivery: delivery)
    }

    init(from decoder: Decoder) throws {
        event = try MidgarSignalEvent(from: decoder)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        claim = try container.decodeIfPresent(MidgarSignalClaim.self, forKey: .claim)
        switch try container.decodeIfPresent(String.self, forKey: .batch) {
        case nil: delivery = .unnumbered
        case "": delivery = .waiting
        case let number?: delivery = .sent(batch: number)
        }
    }

    func encode(to encoder: Encoder) throws {
        try event.encode(to: encoder)
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(claim, forKey: .claim)
        switch delivery {
        case .waiting: try container.encode("", forKey: .batch)
        case .sent(let number): try container.encode(number, forKey: .batch)
        case .unnumbered: break
        }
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
            MidgarSignalEvent(name: saved.event.name, props: saved.event.props).map { MidgarQueuedEvent(event: $0, claim: saved.claim, delivery: saved.delivery) }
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
