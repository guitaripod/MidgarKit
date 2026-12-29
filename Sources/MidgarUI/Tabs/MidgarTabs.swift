#if os(iOS)
import UIKit

/// Runs an app's `UITabBarController` from its ``MidgarTabMap``: the bar's tabs in every window, the sidebar's places and
/// sections once a window has room for them, and the way to every place in either. The app says which screen a place
/// shows, once, whether that becomes a tab or is opened over one.
@available(iOS 18.0, *)
@MainActor
public final class MidgarTabs {
    /// The bar's tabs, in its order, the same in every window.
    public private(set) var barTabs: [UITab] = []
    /// The sidebar's sections by their heading's id, empty until a window has had room for them.
    public private(set) var groups: [String: UITabGroup] = [:]

    private let map: MidgarTabMap
    private weak var host: UITabBarController?
    private let stack: (UIViewController) -> UINavigationController
    private let screen: (String) -> UIViewController?
    private var restTabs: [UITab] = []
    private var detour: Detour?

    /// A place opened over a bar tab because the window had no sidebar to list it.
    private struct Detour {
        let id: String
        weak var screen: UIViewController?
    }

    /// `screen` makes the first screen of the place with an id, nil for one the app does not know; `stack` wraps the ones
    /// that get a tab of their own.
    public init(
        map: MidgarTabMap, in host: UITabBarController,
        stack: @escaping (UIViewController) -> UINavigationController = { UINavigationController(rootViewController: $0) },
        screen: @escaping (String) -> UIViewController?
    ) {
        self.map = map
        self.host = host
        self.stack = stack
        self.screen = screen
        barTabs = map.bar.map(rootTab)
    }

    /// Whether the sidebar's own places have been built, which a phone never needs.
    public var hasBuiltSidebar: Bool { !groups.isEmpty || !restTabs.isEmpty }

    /// Gives the window the tabs it has room for: the bar's alone, or with the sidebar's places and sections after them.
    /// A window that loses its sidebar would list those on its bar otherwise and push the last tabs behind More. Whoever
    /// was in one of them stays there, over the tab it opens from, and moves to its row once the window grows again.
    /// Answers whether the tabs changed.
    @discardableResult
    public func fit(withSidebar: Bool) -> Bool {
        guard let host else { return false }
        if withSidebar { buildSidebar() }
        let selected = host.selectedTab
        let wanted = withSidebar ? barTabs + restTabs + map.sections.compactMap { groups[$0.id] } : barTabs
        guard host.show(tabs: wanted) else { return false }
        if let selected {
            if isListed(selected) { host.selectedTab = selected } else { show(selected.identifier) }
        }
        if withSidebar { endDetour() }
        return true
    }

    /// Moves the place in front from the tab it was opened over to its own row.
    private func endDetour() {
        guard let detour, lists(detour.id) else { return }
        self.detour = nil
        guard let screen = detour.screen, let navigation = currentNavigation, navigation.topViewController === screen else { return }
        navigation.popToRootViewController(animated: false)
        show(detour.id)
    }

    /// The tab of a place, wherever it is listed and whether or not this window shows it.
    public func tab(_ id: String) -> UITab? {
        (barTabs + restTabs).first { $0.identifier == id }
            ?? groups[id]
            ?? groups.values.lazy.compactMap { $0.children.first { $0.identifier == id } }.first
    }

    /// Whether this window has a tab or a row for the place, rather than opening it over another.
    public func lists(_ id: String) -> Bool {
        groups[id] == nil && tab(id).map(isListed) == true
    }

    /// The bar's tab a tab belongs to: itself, or the one its place opens from.
    public func barTab(of tab: UITab?) -> UITab? {
        guard let tab else { return nil }
        let id = map.route(to: tab.identifier).tab
        return barTabs.first { $0.identifier == id }
    }

    /// Brings a place forward at its first screen: its tab where this window lists one, else opened over the tab it
    /// belongs to. Answers the stack it stands on, or nil for a place the app does not know.
    @discardableResult
    public func show(_ id: String) -> UINavigationController? {
        if lists(id), let tab = tab(id) { return bringForward(tab) }
        let route = map.route(to: id)
        let screens = route.pushes.compactMap(named)
        guard screens.count == route.pushes.count, let tab = barTabs.first(where: { $0.identifier == route.tab }) else { return nil }
        let navigation = bringForward(tab)
        for screen in screens { navigation?.pushViewController(screen, animated: false) }
        detour = screens.last.map { Detour(id: id, screen: $0) }
        return navigation
    }

    /// The stack a tab's screens are pushed onto: its own, or the one its section shares.
    public func navigation(of tab: UITab) -> UINavigationController? {
        tab.managingTabGroup?.managingNavigationController ?? tab.viewController as? UINavigationController
    }

    /// The stack in front.
    public var currentNavigation: UINavigationController? {
        host?.selectedTab.flatMap(navigation) ?? host?.selectedViewController as? UINavigationController
    }

    /// Writes what a place's row says now; the sidebar draws it again only when that changed.
    public func describe(_ id: String, title: String? = nil, subtitle: String?, image: UIImage? = nil) {
        guard let tab = tab(id) else { return }
        var changed = false
        if let title, tab.title != title {
            tab.title = title
            tab.viewController?.title = title
            changed = true
        }
        if tab.subtitle != subtitle {
            tab.subtitle = subtitle
            changed = true
        }
        if let image, tab.image !== image {
            tab.image = image
            changed = true
        }
        guard changed, let host, host.hasRoomForSidebar, isListed(tab) else { return }
        host.sidebar.reconfigureItem(for: tab)
    }

    /// Lists `places` after the ones the map gives a section, for rows that come and go: an app's apps, playlists, chats.
    public func list(_ places: [MidgarPlace], in section: String) {
        guard let group = groups[section], let fixed = map.sections.first(where: { $0.id == section })?.places else { return }
        guard group.list(fixed + places, id: \.id, make: childTab), group.selectedChild == nil else { return }
        group.selectedChild = group.children.first
    }

    /// The ids this window's tabs list, top to bottom, each section's heading before its rows: what a test holds the
    /// phone's sidebar to.
    public var listedIDs: [String] {
        (host?.tabs ?? []).flatMap { tab in [tab.identifier] + ((tab as? UITabGroup)?.children.map(\.identifier) ?? []) }
    }

    private func isListed(_ tab: UITab) -> Bool {
        guard let host else { return false }
        return host.tabs.contains { $0 === tab || $0 === tab.parent }
    }

    private func bringForward(_ tab: UITab) -> UINavigationController? {
        host?.selectedTab = tab
        let navigation = navigation(of: tab)
        if tab.managingTabGroup != nil, let first = tab.viewController, navigation?.viewControllers.contains(first) == true {
            navigation?.popToViewController(first, animated: false)
        } else {
            navigation?.popToRootViewController(animated: false)
        }
        return navigation
    }

    private func buildSidebar() {
        guard !hasBuiltSidebar else { return }
        restTabs = map.rest.map { place in
            let tab = rootTab(place)
            tab.preferredPlacement = .sidebarOnly
            return tab
        }
        for section in map.sections {
            groups[section.id] = UITabGroup(
                sidebarSection: section.heading, children: section.places.map(childTab), navigation: UINavigationController(),
                startsFolded: section.startsFolded)
        }
    }

    /// A tab with a stack of its own. Its first screen keeps the bar in sight, though the same screen may hide it where
    /// it is pushed over another tab.
    private func rootTab(_ place: MidgarPlace) -> UITab {
        UITab(place) { [unowned self] in
            let first = named(place.id) ?? UIViewController()
            first.hidesBottomBarWhenPushed = false
            return stack(first)
        }
    }

    private func childTab(_ place: MidgarPlace) -> UITab {
        UITab(place) { [unowned self] in named(place.id) ?? UIViewController() }
    }

    /// The first screen of a place under the name its tab and its rows have, so it says where it is however it opens.
    private func named(_ id: String) -> UIViewController? {
        let first = screen(id)
        if let title = tab(id)?.title ?? map.place(id)?.title { first?.title = title }
        return first
    }
}
#endif
