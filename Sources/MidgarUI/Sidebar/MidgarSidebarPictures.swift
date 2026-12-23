#if canImport(UIKit) && os(iOS)
import UIKit

/// Every picture one sidebar shows, made once for the place it is shown in. The app hands over a picture of any size;
/// this crops it to the place's shape, shrinks it to the place's pixels, bakes the corners in and decodes it, all off
/// the main thread, so the main thread only ever sets a finished bitmap of the right size and no layer clips it. A
/// picture asked for twice while on its way is made once, and one made stays while its item is listed.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarPictures: NSObject {
    /// A picture for one place: its art at a size in points, with corners of a radius, at a screen's scale.
    struct Slot: Hashable, Sendable {
        var art: MidgarSidebarArt
        var size: CGSize
        var radius: CGFloat
        var scale: CGFloat

        func hash(into hasher: inout Hasher) {
            hasher.combine(art)
            hasher.combine(size.width)
            hasher.combine(size.height)
            hasher.combine(radius)
            hasher.combine(scale)
        }
    }

    /// Where the pictures come from: the app, through the sidebar's delegate.
    var source: ((MidgarSidebarArt) async -> UIImage?)?
    /// Where a moving picture comes from, a view that stands in a shelf's place or behind a window's glass: the app, through
    /// the sidebar's delegate.
    var live: ((MidgarSidebarArt) -> UIView?)?

    private var made: [Slot: UIImage] = [:]
    private var making: [Slot: Task<UIImage?, Never>] = [:]
    private var originals: [MidgarSidebarArt: Task<UIImage?, Never>] = [:]

    /// How many pictures were made, for the tests that prove each is made once.
    private(set) var madeCount = 0

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(dropMade), name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
    }

    /// Lets go of every made picture when memory runs short; each is made again the next time it shows.
    @objc private func dropMade() {
        made.removeAll()
    }

    /// The picture for `slot` if it is already made.
    func ready(_ slot: Slot) -> UIImage? {
        made[slot]
    }

    /// The picture for `slot`, made now if it is not yet; nil when the app has none. The app is asked again the next
    /// time after a nil answer, so a picture that fails to load once, or lands later under the same key, still shows.
    func picture(_ slot: Slot) async -> UIImage? {
        if let ready = made[slot] { return ready }
        if let waiting = making[slot] { return await waiting.value }
        let original = original(slot.art)
        let task = Task<UIImage?, Never> {
            guard let image = await original.value else { return nil }
            return await Self.make(image, for: slot)
        }
        making[slot] = task
        let image = await task.value
        making[slot] = nil
        if image == nil, originals[slot.art] == original {
            originals[slot.art] = nil
        }
        if let image, originals[slot.art] != nil {
            made[slot] = image
            madeCount += 1
        }
        return image
    }

    /// Forgets every picture of art no longer listed, so a picture changed under its key is asked for again.
    func keep(only listed: Set<MidgarSidebarArt>) {
        made = made.filter { listed.contains($0.key.art) }
        for (art, task) in originals where !listed.contains(art) {
            task.cancel()
            originals[art] = nil
        }
    }

    /// The app's picture for `art`, asked for once however many places show it.
    private func original(_ art: MidgarSidebarArt) -> Task<UIImage?, Never> {
        if let asked = originals[art] { return asked }
        let source = source
        let task = Task<UIImage?, Never> { await source?(art) }
        originals[art] = task
        return task
    }

    /// `image` cropped to the slot's shape from its centre, as a picture fills its place, at the slot's pixels with the
    /// corners cut, decoded. A symbol image is a drawing, not a photo: it is drawn whole, fitted, in its own colours.
    nonisolated private static func make(_ image: UIImage, for slot: Slot) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            render(image, in: slot)
        }.value
    }

    nonisolated static func render(_ image: UIImage, in slot: Slot) -> UIImage {
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = slot.scale
        format.opaque = false
        let bounds = CGRect(origin: .zero, size: slot.size)
        return UIGraphicsImageRenderer(size: slot.size, format: format).image { context in
            if slot.radius > 0 {
                UIBezierPath(roundedRect: bounds, cornerRadius: min(slot.radius, min(bounds.width, bounds.height) / 2)).addClip()
            }
            context.cgContext.interpolationQuality = .high
            image.draw(in: image.isSymbolImage ? fit(image.size, in: bounds) : fill(image.size, in: bounds))
        }
    }

    /// The rect a picture of `size` fills `bounds` with from its centre, cut where it overflows.
    nonisolated static func fill(_ size: CGSize, in bounds: CGRect) -> CGRect {
        guard size.width > 0, size.height > 0 else { return bounds }
        let scale = max(bounds.width / size.width, bounds.height / size.height)
        let drawn = CGSize(width: size.width * scale, height: size.height * scale)
        return CGRect(x: bounds.midX - drawn.width / 2, y: bounds.midY - drawn.height / 2, width: drawn.width, height: drawn.height)
    }

    /// The rect a picture of `size` fits `bounds` with, whole and centred.
    nonisolated static func fit(_ size: CGSize, in bounds: CGRect) -> CGRect {
        guard size.width > 0, size.height > 0 else { return bounds }
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        let drawn = CGSize(width: size.width * scale, height: size.height * scale)
        return CGRect(x: bounds.midX - drawn.width / 2, y: bounds.midY - drawn.height / 2, width: drawn.width, height: drawn.height)
    }
}

/// A place that shows one sidebar picture: it asks for it when its art changes, shows a made one at once, and drops an
/// answer that comes back after the place moved on to other art.
@available(iOS 17.0, *)
@MainActor
struct MidgarSidebarPictureLoad {
    private(set) var slot: MidgarSidebarPictures.Slot?
    private var task: Task<Void, Never>?

    /// Shows the picture for `slot` through `set`: at once if it is made, else nil now and the picture when it comes.
    /// Nothing happens when the place already shows `slot`.
    mutating func show(_ slot: MidgarSidebarPictures.Slot?, from pictures: MidgarSidebarPictures?, _ set: @escaping @MainActor (UIImage?) -> Void) {
        guard slot != self.slot else { return }
        self.slot = slot
        task?.cancel()
        task = nil
        guard let slot, let pictures else { return set(nil) }
        if let ready = pictures.ready(slot) { return set(ready) }
        set(nil)
        task = Task {
            let image = await pictures.picture(slot)
            guard !Task.isCancelled else { return }
            set(image)
        }
    }
}
#endif
