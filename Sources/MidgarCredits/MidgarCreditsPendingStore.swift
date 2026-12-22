import Foundation
import MidgarCommerce
import MidgarCore

/// A paid and finished credit pack purchase that mako has not confirmed yet.
struct PendingCredit: Codable, Sendable, Equatable {
    let packID: String
    let receipt: MidgarPurchaseReceipt
    let queuedAt: Date
}

/// `<directory>/credits-<app>.json`, rewritten atomically after every change so a relaunch resumes the queue. StoreKit finishes a consumable before mako hears of it, so this file is the only local record that a pack was paid for and not yet credited.
struct CreditsPendingStore: Sendable {
    let fileURL: URL

    init(directory: URL?, appID: String) {
        let base = directory ?? MidgarStateFile.defaultDirectory
        fileURL = base.appendingPathComponent("credits-\(MidgarStateFile.safeName(appID)).json")
    }

    /// The saved queue, or an empty one when the file is missing or unreadable.
    func load() -> [PendingCredit] {
        MidgarStateFile(fileURL).load() ?? []
    }

    /// Replaces the file. Returns false when the disk refused, so the caller can log that a relaunch would lose the queue.
    @discardableResult
    func save(_ pending: [PendingCredit]) -> Bool {
        MidgarStateFile(fileURL).save(pending)
    }
}
