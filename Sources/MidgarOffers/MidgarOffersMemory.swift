import Foundation

/// What this install remembers about offers. It never leaves the device.
struct MidgarOffersMemory: Codable, Sendable, Equatable {
    /// What happened with one campaign here.
    struct Record: Codable, Sendable, Equatable {
        var firstSeen: Date?
        /// How often it was on screen, counted once per place and run of the app.
        var showings = 0
        /// The days the ribbon came out, one entry each time.
        var ribbonDays: [String] = []
        /// The ribbon has done its work: it was closed, or it was opened. The offer itself stays where people look for it.
        var isRibbonOver = false
        /// Where it was last opened.
        var openedAt: String?
        /// The person bought something here after seeing it, so owning the thing later is no surprise.
        var isSettled = false
        var touched: Date
    }

    /// How long a campaign that is gone is remembered, so one that comes back does not start over.
    static let keep: TimeInterval = 90 * 86_400

    /// Decides, together with a campaign's id, whether this install belongs to the share that sees it.
    var seed = UUID().uuidString
    /// How often the app has started since it could show offers.
    var runs = 0
    /// When the offers service last answered.
    var heardAt: Date?
    var records: [String: Record] = [:]

    func record(_ id: String) -> Record? {
        records[id]
    }

    mutating func note(_ id: String, at now: Date, _ change: (inout Record) -> Void) {
        var record = records[id] ?? Record(touched: now)
        record.touched = now
        change(&record)
        records[id] = record
    }

    /// Forgets the campaigns that are neither live nor touched for ``keep``.
    mutating func prune(live: Set<String>, at now: Date) {
        records = records.filter { live.contains($0.key) || now.timeIntervalSince($0.value.touched) < Self.keep }
    }

    /// Where this install falls for a campaign, from 0 up to but not including 1. It never moves, and each campaign draws anew, so the same people are not picked every time.
    func draw(for id: String) -> Double {
        let hash = "\(seed):\(id)".utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01b3 }
        let mixed = (hash ^ (hash >> 33)) &* 0xff51_afd7_ed55_8ccd
        return Double((mixed ^ (mixed >> 33)) >> 11) / Double(UInt64(1) << 53)
    }
}
