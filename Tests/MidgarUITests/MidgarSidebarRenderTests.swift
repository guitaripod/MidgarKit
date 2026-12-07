#if os(iOS)
import Testing
import UIKit
@testable import MidgarUI

/// The sidebar open over a screen, with an item of every kind, a locked row and a locked card, and a folded section,
/// upright and on its side, light and dark. The waits sleep rather than spin the run loop, so the stills the cells
/// fetch on the main actor land before the picture is taken. Look at the PNGs `MIDGAR_SNAPSHOT_DIR` collects: "not blank" is not a pass.
@Suite(.serialized) @MainActor struct MidgarSidebarRenderTests {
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
                MidgarSidebarItem(id: "locked.offer", kind: .offer(MidgarSidebarOffer(symbol: "wand.and.stars", title: "What to Watch", body: "Picks from your own library.", action: "Try Pro")), access: .locked(feature: "whatToWatch")),
            ]),
        ],
        footer: MidgarSidebarFooter(text: "Crucible 2.18.0 (412)", symbol: "flame")
    )

    @Test func rendersEveryKindUpright() async throws {
        try await check("sidebar-upright", size: CGSize(width: 393, height: 852))
    }

    @Test func rendersEveryKindOnItsSide() async throws {
        try await check("sidebar-landscape", size: CGSize(width: 852, height: 393))
    }

    @Test func rendersAFoldedSectionFolded() async throws {
        try await check("sidebar-folded", size: CGSize(width: 393, height: 852), folded: ["library", "you"])
    }

    @Test func rendersTheEndOfTheList() async throws {
        try await check("sidebar-end", size: CGSize(width: 393, height: 852), atEnd: true)
    }

    /// A song's lead: a square cover, here one without a picture, which shows the note instead.
    @Test func rendersASquareLeadWithoutAPictureWithItsMark() async throws {
        var content = Self.content
        let song = MidgarSidebarLead(
            action: "Resume", title: "Idioteque", detail: "Radiohead", progress: 0.3, art: MidgarSidebarArt("missing"),
            shape: .square, placeholderSymbol: "music.note"
        )
        content.sections[0].items[0] = MidgarSidebarItem(id: "resume", kind: .lead(song))
        try await check("sidebar-square-lead", size: CGSize(width: 393, height: 852), content: content)
    }

    #if DEBUG
    /// What VoiceOver reads down the open panel: the header's label and then its name and line, each row by its title,
    /// the one standing for where the person is as selected, a locked row with what unlocks it, a section by its name.
    @Test func readsTheOpenPanelAsVoiceOverWould() async throws {
        let spoken = try await withOpenPanel(size: CGSize(width: 393, height: 852), content: Self.content) { _, overlay in
            MidgarSidebar.spokenElements(in: overlay)
        }
        #expect(spoken.contains("Profile & Settings, Marcus Ahlberg, arch · Home network"), "\(spoken)")
        #expect(spoken.contains("Home, selected"), "\(spoken)")
        #expect(spoken.contains("Search"), "\(spoken)")
        #expect(spoken.contains("Films, with Crucible Pro"), "\(spoken)")
        #expect(spoken.contains("Library"), "\(spoken)")
        #expect(spoken.firstIndex(of: "Home, selected") ?? .max < spoken.firstIndex(of: "Search") ?? 0, "\(spoken)")
    }
    #endif

    /// A header whose label is its name says the name once.
    @Test func aHeaderNamedByItsLabelSaysTheNameOnce() {
        let named = MidgarSidebarHeader(name: "Flaccy", subtitle: "Trial · 5 days left")
        #expect(MidgarSidebarHeaderButton.spokenValue(of: named) == "Trial · 5 days left")
        let labelled = MidgarSidebarHeader(name: "Marcus", subtitle: "arch", spokenLabel: "Profile & Settings")
        #expect(MidgarSidebarHeaderButton.spokenValue(of: labelled) == "Marcus, arch")
        #expect(MidgarSidebarHeaderButton.spokenValue(of: MidgarSidebarHeader(name: "Flaccy", subtitle: "")) == nil)
    }

    @Test func talliesWrapOnlyBetweenEachOther() {
        let line = MidgarSidebarStatusCell.line(of: ["1,284 episodes matched", "37 recaps written"])
        #expect(line == "1,284\u{00A0}episodes\u{00A0}matched\u{00A0}· 37\u{00A0}recaps\u{00A0}written")
        #expect(line.filter { $0 == " " }.count == 1)
    }

    private func check(_ name: String, size: CGSize, content: MidgarSidebarContent = Self.content, folded: Set<String> = [], atEnd: Bool = false) async throws {
        let light = try await snapshot(name, size: size, content: content, folded: folded, atEnd: atEnd, dark: false)
        let dark = try await snapshot(name, size: size, content: content, folded: folded, atEnd: atEnd, dark: true)
        #expect(light != dark, "\(name) looks the same in light and dark")
    }

    private func snapshot(_ name: String, size: CGSize, content: MidgarSidebarContent, folded: Set<String>, atEnd: Bool, dark: Bool) async throws -> Data {
        try await withOpenPanel(size: size, content: content, folded: folded, atEnd: atEnd, dark: dark) { window, _ in
            let image = UIGraphicsImageRenderer(size: size).image { context in
                window.layer.render(in: context.cgContext)
            }
            let data = try #require(image.pngData())
            if let path = ProcessInfo.processInfo.environment["MIDGAR_SNAPSHOT_DIR"], !path.isEmpty {
                let directory = URL(fileURLWithPath: path, isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try data.write(to: directory.appendingPathComponent("ios-\(name)-\(dark ? "dark" : "light").png"))
            }
            return data
        }
    }

    /// The panel open over a striped screen in a window of `size`, standing on Home, handed to `body` once its stills
    /// have landed.
    private func withOpenPanel<T>(
        size: CGSize, content: MidgarSidebarContent, folded: Set<String> = [], atEnd: Bool = false, dark: Bool = false,
        _ body: (UIWindow, MidgarSidebarOverlayView) throws -> T
    ) async throws -> T {
        let previousTheme = MidgarTheme.current
        MidgarTheme.install(RenderFixtures.theme, center: NotificationCenter())
        MidgarSidebarPanel.prefersGlass = false
        defer {
            MidgarTheme.install(previousTheme, center: NotificationCenter())
            MidgarSidebarPanel.prefersGlass = true
        }
        let suite = "midgar.sidebar.render.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(folded.sorted(), forKey: "folds")
        let memory = MidgarSidebarMemory(configuration: MidgarSidebarConfiguration(foldsKey: "folds", purchaseName: "Crucible Pro"), defaults: defaults)

        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        let style: UIUserInterfaceStyle = dark ? .dark : .light
        window.overrideUserInterfaceStyle = style
        let screen = UIViewController()
        screen.view.backgroundColor = .systemBackground
        let stripes = UIStackView(arrangedSubviews: (0..<8).map { index in
            let stripe = UIView()
            stripe.backgroundColor = UIColor(hue: CGFloat(index) / 8, saturation: 0.5, brightness: 0.8, alpha: 1)
            return stripe
        })
        stripes.axis = .vertical
        stripes.distribution = .fillEqually
        stripes.frame = screen.view.bounds
        stripes.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        screen.view.addSubview(stripes)
        window.rootViewController = screen
        window.isHidden = false
        defer { window.isHidden = true }
        screen.view.frame = window.bounds

        let overlay = MidgarSidebarOverlayView(frame: screen.view.bounds, memory: memory, purchaseName: "Crucible Pro")
        overlay.panel.images = { art in art.key == "still" ? Self.still() : art.key == "icon" ? Self.icon() : nil }
        screen.view.addSubview(overlay)
        overlay.panel.show(content, standingOn: "home")
        overlay.place = 1
        try await Task.sleep(for: .milliseconds(600))
        screen.view.setNeedsLayout()
        screen.view.layoutIfNeeded()
        if atEnd {
            overlay.panel.debugScrollToEnd(animated: false)
            try await Task.sleep(for: .milliseconds(600))
        }
        try await Task.sleep(for: .milliseconds(300))
        return try body(window, overlay)
    }

    /// A stand-in app icon, square and unrounded, so the picture shows the row giving it an icon's corners.
    private static func icon() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 120, height: 120)).image { context in
            UIColor(red: 0.04, green: 0.48, blue: 0.26, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 120, height: 120))
            UIColor.white.setFill()
            context.fill(CGRect(x: 30, y: 52, width: 60, height: 16))
        }
    }

    /// A stand-in still: a dusk gradient with a horizon.
    private static func still() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 320, height: 180)).image { context in
            let colors = [UIColor(red: 0.16, green: 0.14, blue: 0.33, alpha: 1).cgColor, UIColor(red: 0.95, green: 0.63, blue: 0.34, alpha: 1).cgColor]
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) else { return }
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 180), options: [])
            UIColor.black.withAlphaComponent(0.6).setFill()
            context.fill(CGRect(x: 0, y: 120, width: 320, height: 60))
        }
    }
}
#endif
