#if os(iOS) || os(visionOS)
import PhotosUI
import QuickLook
import UIKit
import UniformTypeIdentifiers

/// Lets the person choose pictures. The system's picker runs outside the app, so the board sees only what was chosen and needs no permission.
@MainActor
final class BoardPicturePicker: NSObject {
    private var ended: CheckedContinuation<Void, Never>?
    private var chosen: [NSItemProvider] = []

    /// Shows the photo library and returns what the person chose, which still has to be read with ``data(from:)``. Asked twice, as by a double tap, the first asker gets nothing.
    func pick(from presenter: UIViewController, limit: Int) async -> [NSItemProvider] {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = limit
        configuration.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        picker.presentationController?.delegate = self
        end(with: [])
        chosen = []
        await withCheckedContinuation { continuation in
            ended = continuation
            presenter.present(picker, animated: true)
        }
        return chosen
    }

    /// Reads one chosen picture, which may have to come from iCloud first.
    static func data(from provider: NSItemProvider) async -> Data? {
        await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                continuation.resume(returning: data)
            }
        }
    }

    private func end(with providers: [NSItemProvider]) {
        guard let ended else {
            return
        }
        self.ended = nil
        chosen = providers
        ended.resume()
    }
}

extension BoardPicturePicker: PHPickerViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        end(with: results.map(\.itemProvider))
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        end(with: [])
    }
}

/// Lets the person choose pictures from the Files app. The system hands over copies, which are read once and removed.
@MainActor
final class BoardFilePicker: NSObject, UIDocumentPickerDelegate {
    private var ended: CheckedContinuation<[URL], Never>?

    func pick(from presenter: UIViewController) async -> [URL] {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.image], asCopy: true)
        picker.allowsMultipleSelection = true
        picker.delegate = self
        end(with: [])
        return await withCheckedContinuation { continuation in
            ended = continuation
            presenter.present(picker, animated: true)
        }
    }

    nonisolated static func data(from file: URL) -> Data? {
        defer { try? FileManager.default.removeItem(at: file) }
        return try? Data(contentsOf: file)
    }

    private func end(with files: [URL]) {
        ended?.resume(returning: files)
        ended = nil
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        end(with: urls)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        end(with: [])
    }
}

/// Shows pictures large, and lets the person draw on one before it is sent. The copies it needs lie in a folder of their own for as long as they are on screen.
@MainActor
final class BoardPictureShow: NSObject {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("midgar-board", isDirectory: true)
    private var files: [URL] = []
    private var titles: [String] = []
    private var edits = false
    private var onDrawn: ((Data) -> Void)?
    private var hasDrawn = false

    /// Shows pictures, beginning with one of them.
    func show(_ pictures: [Data], first: Int, titles: [String], from presenter: UIViewController) {
        open(pictures, first: first, titles: titles, from: presenter)
    }

    /// Opens a picture to draw on and hands the changed one over once the person is done.
    func draw(on picture: Data, title: String, from presenter: UIViewController, then onDrawn: @escaping (Data) -> Void) {
        edits = true
        self.onDrawn = onDrawn
        open([picture], first: 0, titles: [title], from: presenter)
    }

    private func open(_ pictures: [Data], first: Int, titles: [String], from presenter: UIViewController) {
        clear()
        self.titles = titles
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            files = try pictures.map { picture in
                let file = folder.appendingPathComponent("\(UUID().uuidString).\(Self.isPNG(picture) ? "png" : "jpg")")
                try picture.write(to: file)
                return file
            }
        } catch {
            clear()
            return
        }
        let preview = QLPreviewController()
        preview.dataSource = self
        preview.delegate = self
        preview.currentPreviewItemIndex = first
        presenter.present(preview, animated: true)
    }

    private static func isPNG(_ data: Data) -> Bool {
        data.starts(with: [0x89, 0x50, 0x4E, 0x47])
    }

    private func clear() {
        files = []
        try? FileManager.default.removeItem(at: folder)
    }

    private func close() {
        if hasDrawn, let file = files.first, let data = try? Data(contentsOf: file) {
            onDrawn?(data)
        }
        (edits, hasDrawn, onDrawn) = (false, false, nil)
        clear()
    }
}

extension BoardPictureShow: @preconcurrency QLPreviewControllerDataSource, @preconcurrency QLPreviewControllerDelegate {
    private final class Item: NSObject, QLPreviewItem {
        let previewItemURL: URL?
        let previewItemTitle: String?

        init(url: URL, title: String?) {
            previewItemURL = url
            previewItemTitle = title
        }
    }

    func numberOfPreviewItems(in controller: QLPreviewController) -> Int {
        files.count
    }

    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem {
        Item(url: files[index], title: titles.indices.contains(index) ? titles[index] : nil)
    }

    func previewController(_ controller: QLPreviewController, editingModeFor previewItem: any QLPreviewItem) -> QLPreviewItemEditingMode {
        edits ? .updateContents : .disabled
    }

    func previewController(_ controller: QLPreviewController, didUpdateContentsOf previewItem: any QLPreviewItem) {
        hasDrawn = true
    }

    func previewControllerDidDismiss(_ controller: QLPreviewController) {
        close()
    }
}
#endif
