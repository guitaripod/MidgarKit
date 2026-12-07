#if canImport(UIKit) && os(iOS) && DEBUG
import SwiftUI
import UIKit

/// How the gallery shows the sidebar: the appearance, text size, writing direction and contrast it is drawn in, which
/// sections are folded and which item stands for where the person is.
struct MidgarSidebarLook {
    var style: UIUserInterfaceStyle = .unspecified
    var textSize: UIContentSizeCategory?
    var direction: UITraitEnvironmentLayoutDirection?
    var contrast: UIAccessibilityContrast?
    var folded: Set<String> = []
    var standing: String? = "home"
    var purchaseName: String? = "Crucible Pro"
}

/// The sidebar on its own, outside any app: the panel open over a striped screen with an item of every kind, in the
/// look asked for. Xcode's previews show it and `MidgarSidebarRenderTests` draws the same screen, so a change to the
/// sidebar can be seen and judged in every look without an app around it.
@available(iOS 17.0, *)
@MainActor
enum MidgarSidebarGallery {
    static let content = MidgarSidebarContent(
        header: MidgarSidebarHeader(name: "Marcus Ahlberg", subtitle: "arch · Home network", spokenLabel: "Profile & Settings"),
        sections: [
            MidgarSidebarSection(id: "places", items: [
                MidgarSidebarItem(id: "resume", kind: .lead(MidgarSidebarLead(action: "Resume", title: "Severance", detail: "S2 · E4 · 33 min left", progress: 0.42, art: MidgarSidebarArt("still")))),
                .row("home", title: "Home", symbol: "house"),
                .row("search", title: "Search", symbol: "magnifyingglass"),
                .row("downloads", title: "Downloads", symbol: "arrow.down.circle", badge: "2"),
                .row("live", title: "Live TV", symbol: "antenna.radiowaves.left.and.right", badge: "Beta"),
            ]),
            MidgarSidebarSection(id: "library", title: "Library", items: [
                .row("library.1", title: "Films", symbol: "film", access: .locked(feature: "shortcuts")),
                .row("library.2", title: "Series", symbol: "tv", access: .locked(feature: "shortcuts")),
            ]),
            MidgarSidebarSection(id: "you", title: "You", items: [
                .row("you.watchlist", title: "Watchlist", symbol: "bookmark"),
                .row("you.app", title: "Libra", symbol: "app", badge: "€412", art: MidgarSidebarArt("icon")),
                .row("you.settings", title: "Settings", symbol: "gearshape"),
            ]),
            MidgarSidebarSection(id: "server", title: "Crucible Server", items: [
                MidgarSidebarItem(id: "server", kind: .status(MidgarSidebarStatus(symbol: "server.rack", health: .good, title: "arch", status: "Ready · Pennyroyal", tallies: ["1,284 episodes matched", "37 recaps written"]))),
                MidgarSidebarItem(id: "trouble", kind: .status(MidgarSidebarStatus(symbol: "creditcard", health: .trouble, title: "Credits", status: "None left", isAlarming: true))),
                MidgarSidebarItem(id: "offer", kind: .offer(MidgarSidebarOffer(symbol: "sparkles", title: "Skips that land exactly", body: "And a Previously On before you press play. Free, in about two minutes.", action: "Set Up"))),
                MidgarSidebarItem(id: "locked.offer", kind: .offer(MidgarSidebarOffer(symbol: "wand.and.stars", title: "What to Watch tonight, picked for you", body: "Picks from your own library.", action: "Try Pro")), access: .locked(feature: "whatToWatch")),
            ]),
        ],
        footer: MidgarSidebarFooter(text: "Crucible 2.18.0 (412)", symbol: "flame")
    )

    /// The pictures the gallery's items ask for: a film's still and an app's icon.
    static func image(for art: MidgarSidebarArt) -> UIImage? {
        switch art.key {
        case "still": still()
        case "icon": icon()
        default: nil
        }
    }

    /// A stand-in app icon, square and unrounded, so the picture shows the row giving it an icon's corners.
    static func icon() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 120, height: 120)).image { context in
            UIColor(red: 0.04, green: 0.48, blue: 0.26, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 120, height: 120))
            UIColor.white.setFill()
            context.fill(CGRect(x: 30, y: 52, width: 60, height: 16))
        }
    }

    /// A stand-in still: a dusk gradient with a horizon.
    static func still() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 320, height: 180)).image { context in
            let colors = [UIColor(red: 0.16, green: 0.14, blue: 0.33, alpha: 1).cgColor, UIColor(red: 0.95, green: 0.63, blue: 0.34, alpha: 1).cgColor]
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) else { return }
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 180), options: [])
            UIColor.black.withAlphaComponent(0.6).setFill()
            context.fill(CGRect(x: 0, y: 120, width: 320, height: 60))
        }
    }
}

/// A screen of coloured stripes with the sidebar's panel open over it, drawn in a `MidgarSidebarLook`.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarGalleryScreen: UIViewController {
    let overlay: MidgarSidebarOverlayView
    private let content: MidgarSidebarContent
    private let look: MidgarSidebarLook
    private let suite = "midgar.sidebar.gallery.\(UUID().uuidString)"

    init(_ look: MidgarSidebarLook = MidgarSidebarLook(), content: MidgarSidebarContent = MidgarSidebarGallery.content) {
        self.look = look
        self.content = content
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defaults.set(look.folded.sorted(), forKey: "folds")
        let configuration = MidgarSidebarConfiguration(foldsKey: "folds", purchaseName: look.purchaseName)
        overlay = MidgarSidebarOverlayView(frame: .zero, memory: MidgarSidebarMemory(configuration: configuration, defaults: defaults), purchaseName: look.purchaseName)
        super.init(nibName: nil, bundle: nil)
        overrideUserInterfaceStyle = look.style
        if let textSize = look.textSize { traitOverrides.preferredContentSizeCategory = textSize }
        if let direction = look.direction { traitOverrides.layoutDirection = direction }
        if let contrast = look.contrast { traitOverrides.accessibilityContrast = contrast }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let stripes = UIStackView(arrangedSubviews: (0..<8).map { index in
            let stripe = UIView()
            stripe.backgroundColor = UIColor(hue: CGFloat(index) / 8, saturation: 0.5, brightness: 0.8, alpha: 1)
            return stripe
        })
        stripes.axis = .vertical
        stripes.distribution = .fillEqually
        stripes.frame = view.bounds
        stripes.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(stripes)
        overlay.frame = view.bounds
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.panel.images = { MidgarSidebarGallery.image(for: $0) }
        view.addSubview(overlay)
        overlay.panel.show(content, standingOn: look.standing)
        overlay.place = 1
    }
}

@available(iOS 17.0, *)
@MainActor
private func midgarSidebarPreview(_ look: MidgarSidebarLook = MidgarSidebarLook()) -> UIViewController {
    MidgarSidebarGalleryScreen(look)
}

@available(iOS 17.0, *)
#Preview("Every kind") { midgarSidebarPreview() }
@available(iOS 17.0, *)
#Preview("Dark") { midgarSidebarPreview(MidgarSidebarLook(style: .dark)) }
@available(iOS 17.0, *)
#Preview("Largest text") { midgarSidebarPreview(MidgarSidebarLook(textSize: .accessibilityExtraExtraExtraLarge)) }
@available(iOS 17.0, *)
#Preview("Right to left") { midgarSidebarPreview(MidgarSidebarLook(direction: .rightToLeft)) }
@available(iOS 17.0, *)
#Preview("Increased contrast") { midgarSidebarPreview(MidgarSidebarLook(style: .dark, contrast: .high)) }
@available(iOS 17.0, *)
#Preview("Folded, nothing standing") { midgarSidebarPreview(MidgarSidebarLook(folded: ["library", "you"], standing: nil, purchaseName: nil)) }
@available(iOS 17.0, *)
#Preview("On its side", traits: .landscapeLeft) { midgarSidebarPreview() }
#endif
