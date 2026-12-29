#if os(iOS)
import Testing
import UIKit
@testable import MidgarUI

@MainActor
struct MidgarTabsTests {
    private static func place(_ id: String) -> MidgarPlace { MidgarPlace(id: id, title: id.capitalized, symbol: "star") }

    private final class Page: UIViewController {
        let id: String

        init(_ id: String) {
            self.id = id
            super.init(nibName: nil, bundle: nil)
            hidesBottomBarWhenPushed = true
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    }

    private let host = UITabBarController()

    @available(iOS 18.0, *)
    private func shell() -> MidgarTabs {
        let map = MidgarTabMap(
            bar: ["home", "films"], places: ["home", "films", "money"].map(Self.place),
            sections: [MidgarPlaceSection(Self.place("apps"), places: [Self.place("apps.all")])], parents: ["apps.all": "money"])
        let shell = MidgarTabs(map: map, in: host) { $0 == "nowhere" ? nil : Page($0) }
        host.loadViewIfNeeded()
        shell.fit(withSidebar: false)
        return shell
    }

    private func pages(_ navigation: UINavigationController?) -> [String] {
        navigation?.viewControllers.compactMap { ($0 as? Page)?.id } ?? []
    }

    @available(iOS 18.0, *)
    @Test func aNarrowWindowHasTheBarAloneAndStillOpensEveryPlace() {
        let shell = shell()
        #expect(shell.listedIDs == ["home", "films"])
        #expect(!shell.hasBuiltSidebar)
        #expect(pages(shell.show("films")) == ["films"])
        #expect(pages(shell.show("money")) == ["home", "money"])
        #expect(pages(shell.show("apps.all")) == ["home", "money", "apps.all"])
        #expect(shell.currentNavigation?.viewControllers.map(\.title) == ["Home", "Money", "Apps.All"])
        #expect(shell.show("nowhere") == nil)
    }

    @available(iOS 18.0, *)
    @Test func aRoomyWindowListsThePlacesAndTheSections() {
        let shell = shell()
        #expect(shell.fit(withSidebar: true))
        #expect(shell.listedIDs == ["home", "films", "money", "apps", "apps.all"])
        #expect(!shell.fit(withSidebar: true), "nothing changed")
        #expect(pages(shell.show("money")) == ["money"])
        #expect(host.selectedTab?.identifier == "money")
    }

    /// Whoever is in a place of the sidebar stays in it as the window narrows, and has it as a row again as it widens.
    @available(iOS 18.0, *)
    @Test func thePlaceInFrontOutlivesTheSidebar() {
        let shell = shell()
        shell.fit(withSidebar: true)
        shell.show("money")
        shell.fit(withSidebar: false)
        #expect(host.selectedTab?.identifier == "home")
        #expect(pages(shell.currentNavigation) == ["home", "money"])
        shell.fit(withSidebar: true)
        #expect(host.selectedTab?.identifier == "money")
        #expect(pages(shell.navigation(of: shell.barTabs[0])) == ["home"])
    }

    @available(iOS 18.0, *)
    @Test func rowsThatComeAndGoKeepTheTabsThatStay() throws {
        let shell = shell()
        shell.fit(withSidebar: true)
        shell.list(["apps.a", "apps.b"].map(Self.place), in: "apps")
        let kept = try #require(shell.tab("apps.b"))
        shell.list(["apps.b", "apps.c"].map(Self.place), in: "apps")
        #expect(shell.groups["apps"]?.children.map(\.identifier) == ["apps.all", "apps.b", "apps.c"])
        #expect(shell.tab("apps.b") === kept)
        shell.describe("apps.b", title: "Bee", subtitle: "12 a week")
        #expect(kept.title == "Bee" && kept.subtitle == "12 a week")
    }

    @available(iOS 18.0, *)
    @Test func aTabsFirstScreenKeepsTheBarAndTheSameScreenPushedMayHideIt() {
        let shell = shell()
        #expect(shell.show("films")?.viewControllers.first?.hidesBottomBarWhenPushed == false)
        #expect(shell.show("money")?.topViewController?.hidesBottomBarWhenPushed == true)
    }
}
#endif
