#if os(iOS)
import Testing
import UIKit
@testable import MidgarUI

/// The sidebar's bar button: in front of a first screen's own leading items, never on a pushed screen, gone again
/// without taking the screen's items with it, and still in front after the screen sets its items again either way.
@Suite @MainActor struct MidgarSidebarButtonTests {
    final class Places: NSObject, MidgarSidebarDelegate {
        func sidebarContent(_ sidebar: MidgarSidebar) -> MidgarSidebarContent { MidgarSidebarContent() }
        func sidebarStandingItem(_ sidebar: MidgarSidebar) -> String? { nil }
        func sidebarFront(_ sidebar: MidgarSidebar) -> UIViewController? { nil }
        func sidebar(_ sidebar: MidgarSidebar, didSelect item: MidgarSidebarItem) {}
        func sidebar(_ sidebar: MidgarSidebar, didSelectLocked item: MidgarSidebarItem) {}
        func sidebarDidSelectHeader(_ sidebar: MidgarSidebar) {}
        func sidebarDidSelectFooter(_ sidebar: MidgarSidebar) {}
    }

    /// A sidebar hosted by a controller holding one stack, with everything it holds weakly kept alive.
    @MainActor struct Rig {
        let host = UIViewController()
        let stack = UINavigationController(rootViewController: UIViewController())
        let places = Places()
        let sidebar: MidgarSidebar

        init() {
            sidebar = MidgarSidebar(host: host)
            host.addChild(stack)
            stack.didMove(toParent: host)
            sidebar.delegate = places
        }

        var screen: UIViewController { stack.viewControllers[0] }
    }

    private func ids(_ screen: UIViewController) -> [String?] {
        (screen.navigationItem.leftBarButtonItems ?? []).map(\.accessibilityIdentifier)
    }

    private func item(_ id: String) -> UIBarButtonItem {
        let item = UIBarButtonItem(title: id)
        item.accessibilityIdentifier = id
        return item
    }

    @Test func aBareFirstScreenGetsTheButtonAlone() {
        let rig = Rig()
        rig.sidebar.offerButton(on: rig.screen)
        #expect(ids(rig.screen) == [MidgarSidebar.buttonIdentifier])
        rig.sidebar.offerButton(on: rig.screen)
        #expect(ids(rig.screen) == [MidgarSidebar.buttonIdentifier], "offering twice adds one button")
    }

    @Test func aButtonTheScreenPutThereItselfIsTheOneButton() {
        let rig = Rig()
        let own = rig.sidebar.barButtonItem(identifier: "home.sidebar")
        rig.screen.navigationItem.leftBarButtonItems = [own, item("home.title")]
        rig.sidebar.offerButton(on: rig.screen)
        #expect(ids(rig.screen) == ["home.sidebar", "home.title"])
        #expect(rig.screen.navigationItem.leftBarButtonItems?.first === own)
    }

    @Test func theScreensOwnLeadingItemsFollowTheButton() {
        let rig = Rig()
        let menu = UIBarButtonItem(customView: UIButton(type: .system))
        menu.accessibilityIdentifier = "home.title"
        rig.screen.navigationItem.leftBarButtonItems = [menu, item("home.filter")]
        rig.sidebar.offerButton(on: rig.screen)
        #expect(ids(rig.screen) == [MidgarSidebar.buttonIdentifier, "home.title", "home.filter"])
        #expect(rig.screen.navigationItem.leftBarButtonItems?[1] === menu)

        rig.screen.navigationItem.leftBarButtonItems = [menu]
        rig.sidebar.offerButton(on: rig.screen)
        #expect(ids(rig.screen) == [MidgarSidebar.buttonIdentifier, "home.title"], "a screen that set its items again gets the button back")
    }

    @Test func aScreenThatSetsOneLeadingItemGetsThatOneAfterTheButton() {
        let rig = Rig()
        rig.sidebar.offerButton(on: rig.screen)
        rig.screen.navigationItem.leftBarButtonItem = item("home.title")
        rig.sidebar.offerButton(on: rig.screen)
        #expect(ids(rig.screen) == [MidgarSidebar.buttonIdentifier, "home.title"], "a title set after the button was offered")

        let close = item("close")
        rig.screen.navigationItem.leftBarButtonItem = close
        rig.sidebar.offerButton(on: rig.screen)
        #expect(ids(rig.screen) == [MidgarSidebar.buttonIdentifier, "close"])
        rig.screen.navigationItem.leftBarButtonItem = item("selectAll")
        rig.sidebar.offerButton(on: rig.screen)
        #expect(ids(rig.screen) == [MidgarSidebar.buttonIdentifier, "selectAll"])
        rig.screen.navigationItem.leftBarButtonItem = close
        rig.sidebar.offerButton(on: rig.screen)
        #expect(ids(rig.screen) == [MidgarSidebar.buttonIdentifier, "close"])
        let button = rig.screen.navigationItem.leftBarButtonItems?.first
        rig.sidebar.offerButton(on: rig.screen)
        #expect(rig.screen.navigationItem.leftBarButtonItems?.first === button, "offering again keeps the button it put there")
    }

    @Test func aPushedScreenHasNoButtonAndTheFirstLosesItWhenTheSidebarYields() {
        let rig = Rig()
        let pushed = UIViewController()
        rig.stack.pushViewController(pushed, animated: false)
        rig.sidebar.offerButton(on: pushed)
        #expect(pushed.navigationItem.leftBarButtonItems == nil)

        rig.screen.navigationItem.leftBarButtonItem = item("home.title")
        rig.sidebar.offerButton(on: rig.screen)
        rig.sidebar.delegate = nil
        rig.sidebar.offerButton(on: rig.screen)
        #expect(ids(rig.screen) == ["home.title"])

        rig.screen.navigationItem.leftBarButtonItem = nil
        rig.sidebar.delegate = rig.places
        rig.sidebar.offerButton(on: rig.screen)
        #expect(ids(rig.screen) == [MidgarSidebar.buttonIdentifier])
        rig.sidebar.delegate = nil
        rig.sidebar.offerButton(on: rig.screen)
        #expect(rig.screen.navigationItem.leftBarButtonItems == nil)
    }
}
#endif
