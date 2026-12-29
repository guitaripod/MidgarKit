import CoreGraphics
import Foundation
import ImageIO
#if canImport(UIKit)
import UIKit
#endif

/// A picture of an app, and whether it is the app's solid model, which stands by itself, or the App Store's flat icon,
/// which the portal puts on a tile.
struct PortalPicture: @unchecked Sendable {
    let image: CGImage
    let isSolid: Bool
}

/// Where the portal's pictures come from. The models of all apps ship inside the package, so the network is asked only for
/// one that has changed since or belongs to a newer app.
@MainActor
enum PortalPictures {
    private static let folder = "icons"
    private static let markName = "midgar"

    /// Loads the picture of every app and the mark in the middle, whose id is `nil`, each handed over as it comes.
    static func load(
        _ apps: [MidgarApp],
        maxPixel: CGFloat,
        scale: CGFloat,
        fromNetwork: Bool = true,
        show: @escaping @MainActor (PortalPicture, String?) -> Void
    ) {
        Task {
            guard let mark = await bundled(markName, "webp", maxPixel: maxPixel, scale: scale) else { return }
            show(PortalPicture(image: mark, isSolid: true), nil)
        }
        for app in apps {
            Task { await load(app, maxPixel: maxPixel, scale: scale, fromNetwork: fromNetwork) { show($0, app.appId) } }
        }
    }

    /// Hands over what the package holds of an app at once, then what the catalog has in its place when that is newer.
    static func load(
        _ app: MidgarApp,
        maxPixel: CGFloat,
        scale: CGFloat,
        fromNetwork: Bool = true,
        show: @MainActor (PortalPicture) -> Void
    ) async {
        let shipped = await shipped(app, maxPixel: maxPixel, scale: scale)
        if let shipped { show(shipped) }
        let isShippedSolid = shipped?.isSolid == true
        guard fromNetwork, !(isShippedSolid && isShippedTheNewest(of: app)) else { return }
        if let solid = await midgarLoadCGImage(app.solidURL, maxPixel: maxPixel, scale: scale) {
            show(PortalPicture(image: solid, isSolid: true))
        } else if !isShippedSolid, let flat = await midgarLoadCGImage(app.iconURL, maxPixel: maxPixel, scale: scale) {
            show(PortalPicture(image: flat, isSolid: false))
        }
    }

    /// What the package holds of an app: its model, or its flat icon if it had none when the package was made.
    static func shipped(_ app: MidgarApp, maxPixel: CGFloat, scale: CGFloat) async -> PortalPicture? {
        if let slug = app.slug, let solid = await bundled(slug, "webp", maxPixel: maxPixel, scale: scale) {
            return PortalPicture(image: solid, isSolid: true)
        }
        return await bundled(app.appId, "png", maxPixel: maxPixel, scale: scale).map { PortalPicture(image: $0, isSolid: false) }
    }

    /// Whether the catalog names no other model than the shipped one. A catalog cached by an older version names none.
    static func isShippedTheNewest(of app: MidgarApp) -> Bool {
        app.solidURL == nil || app.solidURL == CatalogService.shippedSolid(app.bundleId)
    }

    private static func bundled(_ name: String, _ type: String, maxPixel: CGFloat, scale: CGFloat) async -> CGImage? {
        guard let url = Bundle.module.url(forResource: name, withExtension: type, subdirectory: folder) else { return nil }
        return await midgarReadCGImage(url, maxPixel: maxPixel, scale: scale)
    }

    /// The sheet an app turns on, ready to be shown without more work on the main thread. Not fetched in Low Data Mode.
    nonisolated static func sheet(_ url: URL) async -> PortalPicture? {
        var request = URLRequest(url: url)
        request.allowsConstrainedNetworkAccess = false
        guard let (data, response) = try? await URLSession.midgar.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200
        else { return nil }
        return unrolled(data).map { PortalPicture(image: $0, isSolid: true) }
    }

    private nonisolated static func unrolled(_ data: Data) -> CGImage? {
        #if canImport(UIKit)
        return UIImage(data: data)?.preparingForDisplay()?.cgImage
        #else
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        #endif
    }
}
