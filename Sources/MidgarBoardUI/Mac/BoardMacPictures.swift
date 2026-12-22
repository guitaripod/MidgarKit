#if os(macOS)
import AppKit
import UniformTypeIdentifiers

/// The pictures on a clipboard or in a drag, taken from it at once, since it may hold something else a moment later. They come as files, as a picture of its own, or as a promise, which is what the small preview of a fresh screenshot gives.
@MainActor
struct BoardMacPictures {
    private let files: [URL]
    private let picture: Data?
    private let promises: [Promise]

    private struct Promise {
        let folder: URL
        let count: Int
        let files: AsyncStream<URL?>
    }

    /// What a page accepts when it is dragged there.
    static var types: [NSPasteboard.PasteboardType] {
        [.fileURL, .png, .tiff] + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }
    }

    /// Whether there is a picture and not words with one beside them, as text copied from a page has.
    static func isOffered(by board: NSPasteboard) -> Bool {
        !files(on: board).isEmpty || (board.availableType(from: [.png, .tiff]) != nil && board.availableType(from: [.string]) == nil)
    }

    init(on board: NSPasteboard, limit: Int) {
        files = Array(Self.files(on: board).prefix(limit))
        picture = files.isEmpty ? board.data(forType: .png) ?? board.data(forType: .tiff) : nil
        let receivers = files.isEmpty && picture == nil ? board.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver] ?? [] : []
        promises = receivers.prefix(limit).compactMap(Self.redeem)
    }

    var count: Int {
        files.count + promises.count + (picture == nil ? 0 : 1)
    }

    /// The pictures themselves. What cannot be read is left out.
    func load() async -> [Data] {
        var found = await Self.read(files) + [picture].compactMap { $0 }
        for promise in promises {
            var kept: [URL] = []
            for await file in promise.files.prefix(promise.count) {
                file.map { kept.append($0) }
            }
            found += await Self.read(kept)
            try? FileManager.default.removeItem(at: promise.folder)
        }
        return found
    }

    /// Reads picture files away from the main thread.
    static func read(_ files: [URL]) async -> [Data] {
        await Task.detached(priority: .userInitiated) {
            files.compactMap { file in
                let isScoped = file.startAccessingSecurityScopedResource()
                defer {
                    if isScoped { file.stopAccessingSecurityScopedResource() }
                }
                return try? Data(contentsOf: file)
            }
        }.value
    }

    /// Asks the person for picture files.
    static func choose(for window: NSWindow) async -> [URL] {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        return await panel.beginSheetModal(for: window) == .OK ? panel.urls : []
    }

    private static func files(on board: NSPasteboard) -> [URL] {
        board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true, .urlReadingContentsConformToTypes: [UTType.image.identifier]]) as? [URL] ?? []
    }

    /// Has the promised files written into a folder of their own.
    private static func redeem(_ promise: NSFilePromiseReceiver) -> Promise? {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("board-drop-\(UUID().uuidString)", isDirectory: true)
        guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil else {
            return nil
        }
        let (files, continuation) = AsyncStream<URL?>.makeStream()
        promise.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: OperationQueue()) { file, error in
            continuation.yield(error == nil ? file : nil)
        }
        return Promise(folder: folder, count: max(1, promise.fileTypes.count), files: files)
    }
}
#endif
