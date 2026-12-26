import Foundation
import MidgarCore

/// What this phone alone knows about passes: who each one is for, the link while it waits, the giver's own name, and a pass that has not been answered yet. None of it leaves the device, except the name in a link the giver sends.
struct MidgarPassesMemory: Codable, Sendable, Equatable {
    var labels: [String: String] = [:]
    var links: [String: URL] = [:]
    /// How the giver signs a pass.
    var signature: String?
    var invitation: MidgarPassInvitation?
    /// When the month a friend lent this person ends or ended.
    var borrowedUntil: Date?
    /// The standing the service last gave, so a sidebar has its ring before the network answers.
    var standing: MidgarPassStanding?

    /// Whether the service has something to say to this person even when they own nothing.
    var isInvolved: Bool {
        borrowedUntil != nil || standing?.passes.isEmpty == false
    }

    /// Writes the labels and links on what the service says, and forgets those of passes that are over.
    mutating func dress(_ standing: MidgarPassStanding) -> MidgarPassStanding {
        let waiting = Set(standing.passes.filter { $0.state == .sent }.map(\.id))
        let known = Set(standing.passes.map(\.id))
        labels = labels.filter { known.contains($0.key) }
        links = links.filter { waiting.contains($0.key) }
        var dressed = standing
        for index in dressed.passes.indices {
            dressed.passes[index].label = labels[dressed.passes[index].id]
            dressed.passes[index].link = links[dressed.passes[index].id]
        }
        return dressed
    }
}

/// Keeps the memory on disk, `<directory>/passes-<slug>.json`.
struct MidgarPassesNotebook: Sendable {
    private let file: MidgarStateFile

    init(directory: URL, slug: String) {
        file = MidgarStateFile(directory.appendingPathComponent("\(MidgarStateFile.safeName("passes-\(slug)")).json"))
    }

    func read() -> MidgarPassesMemory {
        file.load() ?? MidgarPassesMemory()
    }

    /// Written at once and not in the background: the link of a pass is told only once, and must survive an app that is closed right after.
    func write(_ memory: MidgarPassesMemory) {
        _ = file.save(memory)
    }
}
