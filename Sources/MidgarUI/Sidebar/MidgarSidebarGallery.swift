#if canImport(UIKit) && os(iOS) && DEBUG
import MidgarStage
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
                .row("downloads", title: "Downloads", symbol: "arrow.down.circle", badge: "2", tint: MidgarColor(hex: 0x30D158), isLive: true),
                .row("live", title: "Live TV", symbol: "antenna.radiowaves.left.and.right", badge: "Beta", tint: MidgarColor(hex: 0xE50914)),
            ]),
            MidgarSidebarSection(id: "recent", title: "Continue Watching", items: [
                .shelf("recent", title: "Continue Watching", items: [
                    .row("recent.1", title: "Dune: Part Two", symbol: "film", art: MidgarSidebarArt("poster.1", shape: .poster), subtitle: "1 h left", isLive: true),
                    .row("recent.2", title: "Andor", symbol: "tv", art: MidgarSidebarArt("poster.2", shape: .poster), subtitle: "S2 · E3"),
                    .row("recent.3", title: "Arrival", symbol: "film", art: MidgarSidebarArt("poster.3", shape: .poster), access: .locked(feature: "shortcuts")),
                    .row("recent.4", title: "Shōgun", symbol: "tv", art: MidgarSidebarArt("missing", shape: .poster)),
                ]),
            ]),
            MidgarSidebarSection(id: "library", title: "Library", items: [
                .row("library.1", title: "Films", symbol: "film", access: .locked(feature: "shortcuts")),
                .row("library.2", title: "Series", symbol: "tv", access: .locked(feature: "shortcuts")),
            ]),
            MidgarSidebarSection(id: "you", title: "You", items: [
                .row("you.watchlist", title: "Watchlist", symbol: "bookmark.fill", tint: MidgarColor(hex: 0x6438D0), symbolStyle: .tile),
                .row("you.app", title: "Libra", symbol: "app", badge: "€412", art: MidgarSidebarArt("icon")),
                .row("you.settings", title: "Settings", symbol: "gearshape.fill", tint: MidgarColor(hex: 0x8E8E93), symbolStyle: .tile),
            ]),
            MidgarSidebarSection(id: "people", title: "Watching Together", items: [
                .row("people.ana", title: "Ana Ahlberg", symbol: "person.fill", art: MidgarSidebarArt("face", shape: .circle), subtitle: "Watching Severance", isLive: true),
                .row("people.jon", title: "Jon", symbol: "person.fill", art: MidgarSidebarArt("missing", shape: .circle), subtitle: "3 films shared"),
                .row("people.album", title: "OK Computer", symbol: "music.note", art: MidgarSidebarArt("cover", shape: .cover), subtitle: "Radiohead"),
            ]),
            MidgarSidebarSection(id: "now", items: [
                .window("now", title: "Screening Room", symbol: "theatermasks", art: MidgarSidebarArt("still"), detail: "Ana and Jon are watching", isLive: true),
            ]),
            MidgarSidebarSection(id: "pro", items: [
                MidgarSidebarItem(id: "pro", kind: .premium(MidgarSidebarPremium(
                    name: "Crucible Pro", symbol: "sparkles.tv.fill", title: "Every film, skipped to the good part",
                    body: "Recaps before you press play, What to Watch picked from your library, and every server you own.",
                    action: "See Pro", detail: "$39.99 a year, or $79.99 once",
                    look: MidgarHeroLook(atmosphere: .aurora, palette: [MidgarHeroColor(hex: 0xE5A00D), MidgarHeroColor(hex: 0xFF5A36)], motes: .embers, arrangement: .fan),
                    cards: [
                        MidgarSidebarPremium.Card(MidgarSidebarArt("poster.1", shape: .poster), caption: "A recap before every episode"),
                        MidgarSidebarPremium.Card(MidgarSidebarArt("poster.2", shape: .poster), caption: "What to Watch, picked from your own library"),
                        MidgarSidebarPremium.Card(MidgarSidebarArt("poster.3", shape: .poster), caption: "Every server you own"),
                    ],
                    tint: MidgarColor(hex: 0xE5A00D)
                ))),
            ]),
            MidgarSidebarSection(id: "server", title: "Crucible Server", items: [
                MidgarSidebarItem(id: "server", kind: .status(MidgarSidebarStatus(symbol: "server.rack", health: .good, title: "arch", status: "Ready · Pennyroyal", tallies: ["1,284 episodes matched", "37 recaps written"]))),
                MidgarSidebarItem(id: "passes", kind: .status(MidgarSidebarStatus(symbol: "gift", title: "Pass it on", status: "2 to give", tallies: ["1 friend kept it"], ring: MidgarRingLook(own: MidgarHeroColor(hex: 0xE5A00D), friends: [MidgarHeroColor(hex: 0xFF5D8F)], hasRoom: true)))),
                MidgarSidebarItem(id: "trouble", kind: .status(MidgarSidebarStatus(symbol: "creditcard", health: .trouble, title: "Credits", status: "None left", isAlarming: true))),
                MidgarSidebarItem(id: "offer", kind: .offer(MidgarSidebarOffer(symbol: "sparkles", title: "Skips that land exactly", body: "And a Previously On before you press play. Free, in about two minutes.", action: "Set Up", tint: MidgarColor(hex: 0xE5A00D)))),
                MidgarSidebarItem(id: "write", kind: .standing(MidgarSidebarStanding(title: "Report a Bug") { standingCard(follow: $0) })),
                MidgarSidebarItem(id: "locked.offer", kind: .offer(MidgarSidebarOffer(symbol: "wand.and.stars", title: "What to Watch tonight, picked for you", body: "Picks from your own library.", action: "Try Pro")), access: .locked(feature: "whatToWatch")),
            ]),
        ],
        footer: MidgarSidebarFooter(text: "Crucible 2.18.0 (412)", symbol: "flame")
    )

    /// A stand-in for the card an app stands at the panel's foot.
    static func standingCard(follow: @escaping @MainActor () -> Void) -> UIView {
        var look = UIButton.Configuration.filled()
        look.title = "Report a Bug"
        look.subtitle = "Write to me"
        look.image = UIImage(systemName: "ladybug.fill")
        look.imagePadding = MidgarSidebarStyle.cardSpacing
        look.baseBackgroundColor = UIColor(red: 0.09, green: 0.36, blue: 0.25, alpha: 1)
        look.baseForegroundColor = .white
        look.background.cornerRadius = MidgarSidebarStyle.cardRadius
        look.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14)
        let card = UIButton(configuration: look, primaryAction: UIAction { _ in follow() })
        card.contentHorizontalAlignment = .leading
        return card
    }

    /// The pictures the gallery's items ask for: a film's still, an app's icon, posters, a face and an album's cover.
    static func image(for art: MidgarSidebarArt) -> UIImage? {
        switch art.key {
        case "still": still()
        case "icon": icon()
        case "poster.1": poster(hue: 0.08)
        case "poster.2": poster(hue: 0.58)
        case "poster.3": poster(hue: 0.75)
        case "face": face()
        case "cover": cover()
        default: nil
        }
    }

    /// A stand-in poster, larger than any place shows it, so the picture shows it shrunk and cropped to its place.
    static func poster(hue: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 400, height: 600)).image { context in
            let colors = [UIColor(hue: hue, saturation: 0.7, brightness: 0.35, alpha: 1).cgColor, UIColor(hue: hue, saturation: 0.6, brightness: 0.9, alpha: 1).cgColor]
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) else { return }
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 600), options: [])
            UIColor.white.withAlphaComponent(0.85).setFill()
            context.fill(CGRect(x: 60, y: 470, width: 280, height: 26))
        }
    }

    /// A stand-in face: a wide photo, so the circle shows it cropped from the middle.
    static func face() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 300, height: 200)).image { context in
            UIColor(red: 0.85, green: 0.55, blue: 0.45, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 300, height: 200))
            UIColor(red: 0.35, green: 0.2, blue: 0.15, alpha: 1).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 110, y: 40, width: 80, height: 80))
            context.cgContext.fillEllipse(in: CGRect(x: 80, y: 130, width: 140, height: 120))
        }
    }

    /// A stand-in album cover.
    static func cover() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 300, height: 300)).image { context in
            UIColor(red: 0.1, green: 0.3, blue: 0.55, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 300, height: 300))
            UIColor(red: 0.95, green: 0.9, blue: 0.8, alpha: 1).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 75, y: 75, width: 150, height: 150))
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
