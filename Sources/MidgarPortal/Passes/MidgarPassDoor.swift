import Foundation
import MidgarCore
import MidgarOffers
#if os(iOS)
import MidgarUI
import UIKit

/// The ways into the pages about passes and gifts. An app says when; what they show, and whether there is anything to show, is worked out here.
///
/// ```swift
/// func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
///     if contexts.contains(where: { MidgarPassDoor.open($0.url, from: root) }) { return }
/// }
/// ```
@available(iOS 17.0, *)
@MainActor
public enum MidgarPassDoor {
    /// Whether an owner has passes to give or to look after, so a menu may list them.
    public static var isOpen: Bool {
        MidgarPasses.shared?.standing.isWorthShowing ?? false
    }

    /// The menu's words: the title, and how many passes are left or that an app waits.
    public static var row: (title: String, detail: String?) {
        (PassStrings.title, MidgarPasses.shared.map { PassPage.summary($0.standing) })
    }

    /// The owner's ring for a ``MidgarSidebar``, with what it says in words beside it, or nil while there is nothing to give or to look after. List it among the cards, reload the sidebar on `MidgarPasses.didChange`, and give every tap to ``open(sidebarItem:from:)`` first.
    public static func sidebarItem() -> MidgarSidebarItem? {
        guard let standing = MidgarPasses.shared?.standing, standing.isWorthShowing else {
            return nil
        }
        let ring = PassPage.ring(standing, own: PassHost.color, standing.passes.contains { $0.reward != nil } ? PassAppFacts.remembered : PassAppFacts([]))
        let status = MidgarSidebarStatus(symbol: "gift", title: PassStrings.title, status: PassPage.summary(standing), tallies: PassPage.summaryTallies(standing), ring: ring)
        return MidgarSidebarItem(id: sidebarID, kind: .status(status))
    }

    /// Opens the owner's passes when `id` is their entry in the sidebar, and tells whether it was.
    @discardableResult
    public static func open(sidebarItem id: String, from presenter: UIViewController? = nil) -> Bool {
        guard id == sidebarID else {
            return false
        }
        present(from: presenter)
        return true
    }

    /// The id of ``sidebarItem()``.
    public nonisolated static let sidebarID = "midgar.passes"

    /// Takes a link that opened the app. True when it was a pass or a gift of this app, whose page then shows.
    @discardableResult
    public static func open(_ url: URL, from presenter: UIViewController? = nil) -> Bool {
        guard MidgarPasses.shared?.receive(url) == true || MidgarGifts.shared?.receive(url) == true else {
            return false
        }
        presentInvitation(from: presenter)
        return true
    }

    /// Shows the pass or the gift somebody sent, if one waits for an answer, and does nothing while it is on screen already. An app calls it whenever it comes to the front, so one that was opened while the app was busy, or was on screen when it was closed, is not lost. From then on the links inside the app's own messages lead here too.
    @discardableResult
    public static func presentInvitation(from presenter: UIViewController? = nil) -> Bool {
        MidgarLinkDoor.open = { open($0) }
        guard let page = invitationPage() else {
            return false
        }
        if let letter, letter.presentingViewController != nil {
            guard letter.token != page.token else { return true }
            letter.dismiss(animated: false)
        }
        guard let host = presenter ?? Midgar.topViewController(), host.presentedViewController == nil else {
            return false
        }
        letter = page
        host.presentPassPage(page)
        return true
    }

    /// The page about what somebody sent, while it is on screen.
    private static weak var letter: (any PassLetter)?

    /// A gift comes before a pass: whoever has the app for good needs no month of it.
    private static func invitationPage() -> (any PassLetter)? {
        if let gifts = MidgarGifts.shared, let invitation = gifts.invitation {
            return GiftInvitationViewController(gifts, invitation: invitation)
        }
        return MidgarPasses.shared.flatMap { passes in passes.invitation.map { PassInvitationViewController(passes, invitation: $0) } }
    }

    /// Shows what a gift is and costs, and the ones the person gave.
    ///
    /// - Parameter offer: The gift a campaign sells now, or nil to look after the ones that were given.
    @discardableResult
    static func presentGifts(_ offer: MidgarOffer?, from presenter: UIViewController? = nil) -> Bool {
        guard let gifts = MidgarGifts.shared, let host = presenter ?? Midgar.topViewController(), host.presentedViewController == nil else {
            return false
        }
        host.presentPassPage(GiftsViewController(gifts, offer: offer))
        return true
    }

    /// Shows an owner their passes.
    @discardableResult
    public static func present(from presenter: UIViewController? = nil) -> Bool {
        show(from: presenter, isAfterPurchase: false)
    }

    /// Shows an owner the next step with their passes: the friend to send one to, or the app that waits to be picked. Their passes lie behind it.
    static func presentNextStep(from presenter: UIViewController) {
        show(from: presenter, isAfterPurchase: false, begins: true)
    }

    /// Shows a buyer what came with the app, once their purchase is known. It waits a few seconds for that at most, and shows nothing when no passes came of it.
    @discardableResult
    public static func presentAfterPurchase(from presenter: UIViewController? = nil) async -> Bool {
        guard let passes = MidgarPasses.shared, passes.isOn else {
            return false
        }
        for _ in 0..<20 where !passes.standing.owns {
            try? await Task.sleep(for: .milliseconds(250))
        }
        return passes.standing.left > 0 && show(from: presenter, isAfterPurchase: true)
    }

    #if DEBUG
    /// Shows the page named in `MIDGAR_PASSES_PAGE` (`passes`, `bought`, `send`, `pick`, `invitation`, `gifts`, `give`, or `store` for the portal's store) a moment after launch, so each can be looked at in any app beside `MIDGAR_PASSES_REHEARSAL`. Call it once the first screen is up.
    public static func rehearse() {
        guard let page = ProcessInfo.processInfo.environment["MIDGAR_PASSES_PAGE"], !page.isEmpty else { return }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            switch page {
            case "invitation": presentInvitation()
            case "gifts", "give":
                let offer = MidgarOffers.shared?.stock.first(where: \.isGift)
                guard presentGifts(offer) else { return }
                try? await Task.sleep(for: .seconds(1))
                if page == "give" { (Midgar.topViewController()?.navigationController?.viewControllers.first as? GiftsViewController)?.give() }
            case "bought": await presentAfterPurchase()
            case "store":
                guard Midgar.present() else { return }
                try? await Task.sleep(for: .seconds(2))
                (Midgar.topViewController() as? MidgarPortalViewController)?.model.enterStore()
            default:
                guard present() else { return }
                try? await Task.sleep(for: .seconds(1))
                (Midgar.topViewController() as? UINavigationController ?? Midgar.topViewController()?.navigationController)?.viewControllers.lazy
                    .compactMap { $0 as? PassesViewController }.first?.rehearse(page)
            }
        }
    }
    #endif

    @discardableResult
    private static func show(from presenter: UIViewController?, isAfterPurchase: Bool, begins: Bool = false) -> Bool {
        guard let passes = MidgarPasses.shared, passes.standing.isWorthShowing, let host = presenter ?? Midgar.topViewController(), host.presentedViewController == nil else {
            return false
        }
        let page = PassesViewController(passes, isAfterPurchase: isAfterPurchase)
        host.presentPassPage(page)
        if begins { page.begin() }
        return true
    }
}

/// A page about something that was sent to this person, named by its link.
@available(iOS 17.0, *)
@MainActor
protocol PassLetter: UIViewController {
    var token: String { get }
}
#endif
