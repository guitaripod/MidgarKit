#if canImport(AppKit) && !targetEnvironment(macCatalyst)
import AppKit
import MidgarOffers

/// Every campaign that reached this install, whether it shows and if not why, by the names Lifestream counts. It opens from the Midgar card's context menu, on TestFlight and development builds only.
///
/// It is a tool for Marcus and his testers and speaks English.
@MainActor
public final class MidgarOffersInspector: NSObject, NSMenuDelegate {
    private static let shared = MidgarOffersInspector()

    /// Gives `card` a context menu that lists the campaigns, when this is a test install.
    public static func open(fromMenuOf card: NSView) {
        guard MidgarOffers.shared != nil, card.menu == nil else {
            return
        }
        let menu = NSMenu()
        menu.delegate = shared
        card.menu = menu
    }

    public func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let offers = MidgarOffers.shared, offers.isInspectable else {
            return
        }
        menu.addItem(note("Offers: \(MidgarOffersInspectorText.document(offers.standing))"))
        for report in offers.reports {
            menu.addItem(.separator())
            menu.addItem(note(MidgarOffersInspectorText.headline(report)))
            MidgarOffersInspectorText.lines(report).split(separator: "\n").forEach { menu.addItem(note("    \($0)")) }
        }
        menu.addItem(.separator())
        let drafts = item("Show Drafts", #selector(toggleDrafts))
        drafts.state = offers.isShowingDrafts ? .on : .off
        menu.addItem(drafts)
        menu.addItem(item("Ask the Service Now", #selector(ask)))
        menu.addItem(item("Forget What Was Shown Here", #selector(forget)))
    }

    private func note(_ text: String) -> NSMenuItem {
        let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func toggleDrafts() {
        guard let offers = MidgarOffers.shared else { return }
        Task { await offers.showDrafts(!offers.isShowingDrafts) }
    }

    @objc private func ask() {
        Task { await MidgarOffers.shared?.refresh(force: true) }
    }

    @objc private func forget() {
        Task { await MidgarOffers.shared?.forgetWhatWasShown() }
    }
}
#endif
