import Foundation
import MidgarCore

/// What this phone alone knows about gifts: who each one is for, the giver's own name, who gave the ones that were opened here, and a gift that has not been answered yet. None of it leaves the device, except the name in a link the giver sends.
struct MidgarGiftsMemory: Codable, Sendable, Equatable {
    /// Who each gift is for, by its id. A name is written before the gift is known, because the payment comes first.
    var labels: [String: String] = [:]
    var signature: String?
    /// The name of whoever gave an entitlement.
    var givers: [String: String] = [:]
    var invitation: MidgarGiftInvitation?
    /// The standing the service last gave, so the store has its shelf before the network answers.
    var standing: MidgarGiftStanding?
    /// Whether they paid for a gift or opened one here, so the service has something to say to them whatever they own.
    var isInvolved = false

    /// Writes the names on what the service says.
    func dress(_ standing: MidgarGiftStanding) -> MidgarGiftStanding {
        var dressed = standing
        for index in dressed.given.indices {
            dressed.given[index].label = labels[dressed.given[index].id]
            dressed.given[index].link = dressed.given[index].link.map { MidgarPassLink.signed($0, by: signature) }
        }
        for index in dressed.received.indices {
            dressed.received[index].giver = givers[dressed.received[index].entitlement]
        }
        return dressed
    }
}

/// Keeps the memory on disk, `<directory>/gifts-<slug>.json`.
struct MidgarGiftsNotebook: Sendable {
    private let file: MidgarStateFile

    init(directory: URL, slug: String) {
        file = MidgarStateFile(directory.appendingPathComponent("\(MidgarStateFile.safeName("gifts-\(slug)")).json"))
    }

    func read() -> MidgarGiftsMemory {
        file.load() ?? MidgarGiftsMemory()
    }

    /// Written at once and not in the background: what was paid for must survive an app that is closed right after.
    func write(_ memory: MidgarGiftsMemory) {
        _ = file.save(memory)
    }
}
