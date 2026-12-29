#if os(iOS)
import UIKit

@available(iOS 18.0, *)
extension UITab {
    /// The tab of a place, which shows what `screen` makes the first time it comes forward.
    public convenience init(_ place: MidgarPlace, screen: @escaping @MainActor () -> UIViewController) {
        self.init(title: place.title, image: UIImage(systemName: place.symbol), identifier: place.id) { _ in screen() }
        wearSelectedSymbol(of: place)
    }

    /// A row that shows nothing itself: its group's own screen stands for it, or the app opens something over the tab
    /// in front when it is tapped.
    public convenience init(row place: MidgarPlace) {
        self.init(title: place.title, image: UIImage(systemName: place.symbol), identifier: place.id, viewControllerProvider: nil)
        wearSelectedSymbol(of: place)
    }

    private func wearSelectedSymbol(of place: MidgarPlace) {
        guard #available(iOS 26.1, *), let symbol = place.selectedSymbol else { return }
        selectedImage = UIImage(systemName: symbol)
    }
}

@available(iOS 18.0, *)
extension UITabGroup {
    /// A section only the sidebar has: a heading that folds, over rows that share `navigation`. It is never a
    /// destination, so what UIKit asks it for is an empty screen nobody sees.
    public convenience init(
        sidebarSection heading: MidgarPlace, children: [UITab] = [], navigation: UINavigationController? = nil, startsFolded: Bool = false
    ) {
        self.init(
            title: heading.title, image: UIImage(systemName: heading.symbol), identifier: heading.id, children: children
        ) { _ in UIViewController() }
        preferredPlacement = .sidebarOnly
        sidebarAppearance = .rootSection
        if let navigation { managingNavigationController = navigation }
        if #available(iOS 26.1, *), startsFolded { isCollapsedByDefault = true }
    }

    /// Lists `wanted`, only when that changes which rows there are or their order: setting the same children again
    /// closes what is open in them. The selected row stays selected while it is still listed. Answers whether it changed.
    @discardableResult
    public func list(_ wanted: [UITab]) -> Bool {
        guard children.map(\.identifier) != wanted.map(\.identifier) else { return false }
        let selected = selectedChild
        children = wanted
        if let selected, wanted.contains(where: { $0 === selected }) { selectedChild = selected }
        return true
    }

    /// Lists a row for each of `entries`, keeping the tab of every one already listed, so an open screen survives a
    /// refresh, then lets `show` write what each row says now.
    @discardableResult
    public func list<Entry>(
        _ entries: [Entry], id: (Entry) -> String, make: (Entry) -> UITab, show: (UITab, Entry) -> Void = { _, _ in }
    ) -> Bool {
        let kept = Dictionary(children.map { ($0.identifier, $0) }, uniquingKeysWith: { first, _ in first })
        return list(entries.map { entry in
            let tab = kept[id(entry)] ?? make(entry)
            show(tab, entry)
            return tab
        })
    }
}

@available(iOS 18.0, *)
extension UITabBarController {
    /// Whether the window has room for the system's sidebar, out or not.
    public var hasRoomForSidebar: Bool {
        if #available(iOS 27.0, *) { return sidebar.isAvailable }
        return traitCollection.horizontalSizeClass == .regular
    }

    /// Whether the system's sidebar is on screen.
    public var isSidebarOut: Bool { hasRoomForSidebar && !sidebar.isHidden }

    /// Sets `wanted` only when it differs from the tabs there are, because setting them lays every one out again.
    /// Answers whether it did.
    @discardableResult
    public func show(tabs wanted: [UITab]) -> Bool {
        guard tabs.map(\.identifier) != wanted.map(\.identifier) else { return false }
        setTabs(wanted, animated: false)
        return true
    }
}
#endif
