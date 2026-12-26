import Foundation
import MidgarOffers
#if os(iOS)
import UIKit

/// The ways into the pages about passes. An app says when; what they show, and whether there is anything to show, is worked out here.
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
        let standing = MidgarPasses.shared?.standing
        let detail = standing?.ready.isEmpty == false ? PassStrings.pick : standing.flatMap { $0.left > 0 ? PassStrings.left($0.left) : nil }
        return (PassStrings.title, detail)
    }

    /// Takes a link that opened the app. True when it was a pass of this app, whose page then shows.
    @discardableResult
    public static func open(_ url: URL, from presenter: UIViewController? = nil) -> Bool {
        guard let passes = MidgarPasses.shared, passes.receive(url) else {
            return false
        }
        presentInvitation(from: presenter)
        return true
    }

    /// Shows the pass somebody sent, if one waits for an answer. An app that was busy when the link arrived, with its first run for instance, calls it once it is not.
    @discardableResult
    public static func presentInvitation(from presenter: UIViewController? = nil) -> Bool {
        guard let passes = MidgarPasses.shared, let invitation = passes.invitation, let host = presenter ?? Midgar.topViewController(), host.presentedViewController == nil else {
            return false
        }
        host.presentPassPage(PassInvitationViewController(passes, invitation: invitation))
        return true
    }

    /// Shows an owner their passes.
    @discardableResult
    public static func present(from presenter: UIViewController? = nil) -> Bool {
        show(from: presenter, isAfterPurchase: false)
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

    private static func show(from presenter: UIViewController?, isAfterPurchase: Bool) -> Bool {
        guard let passes = MidgarPasses.shared, passes.standing.isWorthShowing, let host = presenter ?? Midgar.topViewController(), host.presentedViewController == nil else {
            return false
        }
        host.presentPassPage(PassesViewController(passes, isAfterPurchase: isAfterPurchase))
        return true
    }
}
#endif
