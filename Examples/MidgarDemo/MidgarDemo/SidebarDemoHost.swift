import MidgarKit
import UIKit

/// The demo's window: one stack, the sidebar over its first screen, and an item of every kind in it. A locked row or
/// card offers "Midgar Demo Pro", which here unlocks for nothing, so the funnel can be walked end to end.
final class SidebarDemoHost: UIViewController {
    private let stack = UINavigationController()
    private lazy var sidebar = MidgarSidebar(host: self, configuration: MidgarSidebarConfiguration(purchaseName: "Midgar Demo Pro"))
    private var place = "home"
    private var isUnlocked = false
    private var downloads = 3

    override func viewDidLoad() {
        super.viewDidLoad()
        addChild(stack)
        stack.view.frame = view.bounds
        stack.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(stack.view)
        stack.didMove(toParent: self)
        stack.navigationBar.prefersLargeTitles = true
        stack.delegate = self
        stack.setViewControllers([screen(for: place)], animated: false)
        sidebar.delegate = self
        sidebar.install()
        registerForTraitChanges([UITraitHorizontalSizeClass.self]) { (self: Self, _: UITraitCollection) in
            self.sidebar.widthChanged()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        sidebar.warm()
        sidebar.peekWhenDue()
    }

    private func screen(for id: String) -> UIViewController {
        switch id {
        case "portal": SettingsDemoViewController()
        default: SidebarDemoScreen(title: sidebarContent(sidebar).item(id)?.title ?? "Home")
        }
    }

    private func go(to id: String) {
        place = id
        stack.setViewControllers([screen(for: id)], animated: false)
        sidebar.reload()
    }

    private func push(_ title: String) {
        stack.pushViewController(SidebarDemoScreen(title: title), animated: true)
    }

    /// What the app would sell, leading with what was tapped: here a sheet that unlocks it.
    private func offer(_ item: MidgarSidebarItem) {
        guard case .locked(let feature) = item.access else { return }
        let sheet = UIAlertController(title: "Midgar Demo Pro", message: "Leads with \(feature), then goes to \(item.title).", preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Unlock", style: .default) { [weak self] _ in
            guard let self else { return }
            isUnlocked = true
            if case .row = item.kind { go(to: item.id) } else { sidebar.reload() }
        })
        sheet.addAction(UIAlertAction(title: "Not Now", style: .cancel))
        stack.present(sheet, animated: true)
    }

    /// The demo's stand-in still: a dusk gradient with a horizon.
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

extension SidebarDemoHost: MidgarSidebarDelegate {
    func sidebarContent(_ sidebar: MidgarSidebar) -> MidgarSidebarContent {
        let access: MidgarSidebarItem.Access = isUnlocked ? .open : .locked(feature: "Collections")
        return MidgarSidebarContent(
            header: MidgarSidebarHeader(name: "Midgar Demo", subtitle: "Every kind of item"),
            sections: [
                MidgarSidebarSection(id: "places", items: [
                    MidgarSidebarItem(id: "resume", kind: .lead(MidgarSidebarLead(action: "Resume", title: "The Long Dusk", detail: "Chapter 3 · 12 min left", progress: 0.42, art: MidgarSidebarArt("dusk")))),
                    .row("home", title: "Home", symbol: "house"),
                    .row("portal", title: "Portal", symbol: "square.grid.2x2"),
                    .row("downloads", title: "Downloads", symbol: "arrow.down.circle", badge: downloads > 0 ? "\(downloads)" : nil),
                    .row("live", title: "Live", symbol: "antenna.radiowaves.left.and.right", badge: "Beta"),
                ]),
                MidgarSidebarSection(id: "collections", title: "Collections", items: [
                    .row("favourites", title: "Favourites", symbol: "star", access: access),
                    .row("archive", title: "Archive", symbol: "archivebox", access: access),
                ]),
                MidgarSidebarSection(id: "you", title: "You", items: [
                    .row("watchlist", title: "Watchlist", symbol: "bookmark"),
                    .row("settings", title: "Settings", symbol: "gearshape"),
                ]),
                MidgarSidebarSection(id: "service", title: "Service", items: [
                    MidgarSidebarItem(id: "server", kind: .status(MidgarSidebarStatus(symbol: "server.rack", health: .good, title: "arch", status: "Ready", tallies: ["1,284 matched", "37 written"]))),
                    MidgarSidebarItem(id: "credits", kind: .status(MidgarSidebarStatus(symbol: "creditcard", health: .trouble, title: "Credits", status: "None left", isAlarming: true))),
                    MidgarSidebarItem(id: "setup", kind: .offer(MidgarSidebarOffer(symbol: "sparkles", title: "Set up the server", body: "Free, in about two minutes.", action: "Set Up"))),
                    MidgarSidebarItem(id: "picks", kind: .offer(MidgarSidebarOffer(symbol: "wand.and.stars", title: "What to Watch", body: "Picks from your own library.", action: "Try Pro")), access: isUnlocked ? .open : .locked(feature: "What to Watch")),
                ]),
            ],
            footer: MidgarSidebarFooter(text: "Midgar Demo 1.0", symbol: "sparkles")
        )
    }

    func sidebarStandingItem(_ sidebar: MidgarSidebar) -> String? {
        place
    }

    func sidebarFront(_ sidebar: MidgarSidebar) -> UIViewController? {
        guard stack.viewControllers.count == 1, stack.presentedViewController == nil, stack.transitionCoordinator == nil else { return nil }
        return stack.topViewController
    }

    func sidebar(_ sidebar: MidgarSidebar, didSelect item: MidgarSidebarItem) {
        switch item.kind {
        case .row:
            if item.id == "downloads" { downloads = 0 }
            go(to: item.id)
        case .lead, .status, .offer:
            push(item.title)
        }
    }

    func sidebar(_ sidebar: MidgarSidebar, didSelectLocked item: MidgarSidebarItem) {
        offer(item)
    }

    func sidebarDidSelectHeader(_ sidebar: MidgarSidebar) {
        push("Profile")
    }

    func sidebarDidSelectFooter(_ sidebar: MidgarSidebar) {
        push("About")
    }

    func sidebarYieldsToSystem(_ sidebar: MidgarSidebar) -> Bool {
        MidgarSidebar.padRule(traitCollection)
    }

    func sidebar(_ sidebar: MidgarSidebar, imageFor art: MidgarSidebarArt) async -> UIImage? {
        Self.still()
    }
}

extension SidebarDemoHost: UINavigationControllerDelegate {
    func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool) {
        sidebar.offerButton(on: viewController)
    }
}

/// A screen the sidebar goes to: a long list, so a swipe over it has rows under the finger.
final class SidebarDemoScreen: UITableViewController {
    init(title: String) {
        super.init(style: .insetGrouped)
        self.title = title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        40
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        var content = cell.defaultContentConfiguration()
        content.text = "\(title ?? "") \(indexPath.row + 1)"
        cell.contentConfiguration = content
        return cell
    }
}
