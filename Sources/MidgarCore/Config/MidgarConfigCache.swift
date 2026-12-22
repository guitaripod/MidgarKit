import Foundation

/// The last-good JWS on disk, `<directory>/config-<slug>.jws`. It is plain text from the server, so every read is verified again before use.
struct MidgarConfigCache: Sendable {
    let fileURL: URL

    init(directory: URL?, slug: String) {
        let base = directory ?? MidgarStateFile.defaultDirectory
        fileURL = base.appendingPathComponent("config-\(MidgarStateFile.safeName(slug)).jws")
    }

    func read() -> String? {
        MidgarStateFile(fileURL).read().flatMap { String(data: $0, encoding: .utf8) }
    }

    /// Writes atomically, creating the directory. Returns false when the disk refused, which only costs the offline fallback.
    @discardableResult
    func write(_ jws: String) -> Bool {
        MidgarStateFile(fileURL).write(Data(jws.utf8))
    }
}
