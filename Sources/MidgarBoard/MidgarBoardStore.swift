import Foundation
import MidgarCore

/// The board's files. The record is one small state file; pictures lie beside it while only this device has them, and in the caches once the service has them too.
///
/// The cached pictures can be fetched again, so they are bounded: at most thirty days old and forty megabytes together, the longest unseen going first. They are cleaned when the board starts and every hour for as long as the app runs, and reading one counts as seeing it.
actor MidgarBoardStore {
    struct Limits: Sendable {
        var age: TimeInterval = 30 * 86_400
        var bytes = 40 * 1_024 * 1_024
        var interval: Duration = .seconds(3_600)
    }

    private let file: MidgarStateFile
    private let waiting: URL
    private let cache: URL
    private let limits: Limits
    private let now: @Sendable () -> Date
    private var newestSave = 0
    private var cleaning: Task<Void, Never>?

    init(appID: String, directory: URL = MidgarStateFile.defaultDirectory, caches: URL = MidgarBoardStore.defaultCaches, limits: Limits = Limits(), now: @escaping @Sendable () -> Date = { Date() }) {
        let name = MidgarStateFile.safeName(appID)
        file = MidgarStateFile(directory.appendingPathComponent("board-\(name).json"))
        waiting = directory.appendingPathComponent("Board/\(name)", isDirectory: true)
        cache = caches.appendingPathComponent("Board/\(name)", isDirectory: true)
        self.limits = limits
        self.now = now
    }

    deinit {
        cleaning?.cancel()
    }

    static var defaultCaches: URL {
        (FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory)
            .appendingPathComponent("Midgar", isDirectory: true)
    }

    /// The record of the last run. Pictures nothing refers to any more go, and the hourly cleaning begins.
    func open() -> MidgarBoardRecord {
        let record = file.load(MidgarBoardRecord.self) ?? MidgarBoardRecord()
        dropWaiting(except: record.picturesInUse)
        beginCleaning()
        return record
    }

    /// Writes the record unless a newer one was written already: saves are asked for from tasks, which may overtake each other.
    func save(_ record: MidgarBoardRecord, number: Int) {
        guard number > newestSave else {
            return
        }
        newestSave = number
        if !file.save(record.bounded) {
            MidgarBoardLog.error("the board's record could not be written")
        }
    }

    /// Forgets everything: the record, the pictures that wait and those in the cache.
    func erase(number: Int) {
        newestSave = max(newestSave, number)
        file.remove()
        for directory in [waiting, cache] {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    /// Keeps a picture's bytes until the service has them. False when the disk refused, and then the picture cannot be sent.
    func add(_ data: Data, for id: UUID) -> Bool {
        write(data, to: waiting, id: id)
    }

    /// The bytes of a picture that waits, for sending it.
    func waitingData(_ id: UUID) -> Data? {
        try? Data(contentsOf: Self.file(id, in: waiting))
    }

    /// The bytes of a picture this device has, waiting or cached.
    func data(_ id: UUID) -> Data? {
        if let data = waitingData(id) {
            return data
        }
        let url = Self.file(id, in: cache)
        guard let data = try? Data(contentsOf: url) else {
            return nil
        }
        touch(url)
        return data
    }

    /// Moves a picture the service now has to the cache.
    func settle(_ id: UUID) {
        guard let data = waitingData(id) else {
            return
        }
        keep(data, for: id)
        discard(id)
    }

    /// Keeps bytes that came from the service.
    func keep(_ data: Data, for id: UUID) {
        _ = write(data, to: cache, id: id)
    }

    /// Drops a picture that will not be sent.
    func discard(_ id: UUID) {
        try? FileManager.default.removeItem(at: Self.file(id, in: waiting))
    }

    /// Drops the pictures of a deleted conversation, wherever they lie.
    func forget(_ ids: [UUID]) {
        for id in ids {
            discard(id)
            try? FileManager.default.removeItem(at: Self.file(id, in: cache))
        }
    }

    /// Brings the cache back under its limits.
    func clean() {
        var kept = cachedFiles()
        let oldest = now().addingTimeInterval(-limits.age)
        for item in kept where item.seenAt < oldest {
            try? FileManager.default.removeItem(at: item.url)
        }
        kept.removeAll { $0.seenAt < oldest }
        var total = kept.reduce(0) { $0 + $1.bytes }
        for item in kept.sorted(by: { $0.seenAt < $1.seenAt }) where total > limits.bytes {
            try? FileManager.default.removeItem(at: item.url)
            total -= item.bytes
        }
    }

    private func beginCleaning() {
        guard cleaning == nil else {
            return
        }
        let interval = limits.interval
        cleaning = Task { [weak self] in
            while !Task.isCancelled {
                await self?.clean()
                try? await Task.sleep(for: interval)
            }
        }
    }

    private struct CachedFile {
        let url: URL
        let bytes: Int
        let seenAt: Date
    }

    private func cachedFiles() -> [CachedFile] {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: cache, includingPropertiesForKeys: Array(keys))) ?? []
        return urls.map { url in
            let values = try? url.resourceValues(forKeys: keys)
            return CachedFile(url: url, bytes: values?.fileSize ?? 0, seenAt: values?.contentModificationDate ?? .distantPast)
        }
    }

    private func touch(_ url: URL) {
        try? FileManager.default.setAttributes([.modificationDate: now()], ofItemAtPath: url.path)
    }

    private func dropWaiting(except ids: Set<UUID>) {
        let names = Set(ids.map { Self.file($0, in: waiting).lastPathComponent })
        let urls = (try? FileManager.default.contentsOfDirectory(at: waiting, includingPropertiesForKeys: nil)) ?? []
        for url in urls where !names.contains(url.lastPathComponent) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func write(_ data: Data, to directory: URL, id: UUID) -> Bool {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: Self.file(id, in: directory), options: .atomic)
            return true
        } catch {
            MidgarBoardLog.error("a picture could not be written: \(type(of: error))")
            return false
        }
    }

    private static func file(_ id: UUID, in directory: URL) -> URL {
        directory.appendingPathComponent(id.uuidString.lowercased())
    }
}
