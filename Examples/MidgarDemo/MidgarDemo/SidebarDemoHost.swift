import MidgarKit
import UIKit

/// The demo's window: one stack, the sidebar over its first screen, and an item of every kind in it. A locked row or
/// card offers "Midgar Demo Pro", which here unlocks for nothing, so the funnel can be walked end to end.
final class SidebarDemoHost: UIViewController {
    private let stack = UINavigationController()
    private lazy var sidebar = MidgarSidebar(host: self, configuration: MidgarSidebarConfiguration(purchaseName: "Midgar Demo Pro", isStaged: {
        ProcessInfo.processInfo.environment["MIDGAR_DEMO_STAGED"] != nil
    }))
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
}

extension SidebarDemoHost: MidgarSidebarDelegate {
    func sidebarContent(_ sidebar: MidgarSidebar) -> MidgarSidebarContent {
        SidebarDemoOutline.content(isUnlocked: isUnlocked, downloads: downloads)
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
        case .lead, .status, .offer, .shelf, .premium, .window:
            push(item.title)
        case .standing:
            MidgarBugBoard.open(sidebarItem: item.id)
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
        UIImage(cgImage: SidebarDemoOutline.picture(art))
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

    /// The ribbon of a rehearsed campaign (`MIDGAR_OFFERS_REHEARSAL`) lands on this list as it does on an app's first screen.
    override func viewDidLoad() {
        super.viewDidLoad()
        MidgarOfferRibbon.attach(to: self) { _ in MidgarPassDoor.present() }
    }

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
