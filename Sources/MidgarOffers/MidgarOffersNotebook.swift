import Foundation
import MidgarCore

/// Keeps the memory on disk, `<directory>/offers-memory-<slug>.json`, off the main thread. Writes that come faster than the disk takes them are folded into the newest.
struct MidgarOffersNotebook: Sendable {
    private let file: MidgarStateFile
    private let pages: AsyncStream<MidgarOffersMemory>.Continuation

    init(directory: URL, slug: String) {
        let file = MidgarStateFile(directory.appendingPathComponent("\(MidgarStateFile.safeName("offers-memory-\(slug)")).json"))
        let (stream, continuation) = AsyncStream.makeStream(of: MidgarOffersMemory.self, bufferingPolicy: .bufferingNewest(1))
        self.file = file
        pages = continuation
        Task.detached(priority: .utility) {
            for await memory in stream {
                _ = file.save(memory)
            }
        }
    }

    func read() async -> MidgarOffersMemory {
        await Task.detached { [file] in file.load() }.value ?? MidgarOffersMemory()
    }

    func write(_ memory: MidgarOffersMemory) {
        pages.yield(memory)
    }
}
