#if canImport(AppKit) && !canImport(UIKit)
import AppKit
import MidgarCore
import MidgarOffers
import SwiftUI

/// The way into passes and gifts for an app on the Mac: a button for its settings, a sheet after a purchase, and the answer to a link somebody sent.
@available(macOS 14.0, *)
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

    /// Shows an owner their passes as a sheet.
    @discardableResult
    public static func present(from presenter: NSViewController? = nil) -> Bool {
        guard let passes = MidgarPasses.shared, passes.standing.isWorthShowing else { return false }
        return show(PassSheetController(PassDesk(passes, page: .owner)), from: presenter)
    }

    /// Shows an owner the next step with their passes: the friend to send one to, or the app that waits to be picked.
    @discardableResult
    static func presentNextStep(from presenter: NSViewController) -> Bool {
        guard let passes = MidgarPasses.shared, passes.standing.isWorthShowing else { return false }
        let page: PassDesk.Page = passes.standing.ready.first.map { .pick($0) } ?? (passes.standing.left > 0 ? .send : .owner)
        return show(PassSheetController(PassDesk(passes, page: page)), from: presenter)
    }

    /// Shows a buyer what came with the app, once their purchase is known. It waits a few seconds for that at most, and shows nothing when no passes came of it.
    @discardableResult
    public static func presentAfterPurchase(from presenter: NSViewController? = nil) async -> Bool {
        guard let passes = MidgarPasses.shared, passes.isOn else { return false }
        for _ in 0..<20 where !passes.standing.owns {
            try? await Task.sleep(for: .milliseconds(250))
        }
        guard passes.standing.left > 0, passes.standing.isWorthShowing else { return false }
        return show(PassSheetController(PassDesk(passes, page: .owner, isAfterPurchase: true)), from: presenter)
    }

    /// Takes a link that opened the app. True when it was a pass or a gift of this app, whose page then shows.
    @discardableResult
    public static func open(_ url: URL, from presenter: NSViewController? = nil) -> Bool {
        guard MidgarPasses.shared?.receive(url) == true || MidgarGifts.shared?.receive(url) == true else { return false }
        presentInvitation(from: presenter)
        return true
    }

    /// Shows the pass or the gift somebody sent, if one waits for an answer, and does nothing while it is on screen already. An app calls it whenever it comes to the front.
    ///
    /// A gift comes before a pass: whoever has the app for good needs no month of it. From then on the links inside the app's own messages lead here too.
    @discardableResult
    public static func presentInvitation(from presenter: NSViewController? = nil) -> Bool {
        MidgarLinkDoor.open = { open($0) }
        guard let token = MidgarGifts.shared?.invitation?.token ?? MidgarPasses.shared?.invitation?.token else { return false }
        if let letter, letter.sheet?.view.window != nil {
            guard letter.token != token else { return true }
            letter.sheet?.dismiss(nil)
        }
        let sheet: PassSheetController? = if let gifts = MidgarGifts.shared, let invitation = gifts.invitation {
            PassSheetController(GiftDesk(gifts, page: .invitation(invitation)))
        } else {
            MidgarPasses.shared.flatMap { passes in passes.invitation.map { PassSheetController(PassDesk(passes, page: .invitation($0))) } }
        }
        guard let sheet, show(sheet, from: presenter) else { return false }
        letter = Letter(token: token, sheet: sheet)
        return true
    }

    /// Shows what a gift is and costs, and the ones the person gave.
    ///
    /// - Parameter offer: The gift a campaign sells now, or nil to look after the ones that were given.
    @discardableResult
    static func presentGifts(_ offer: MidgarOffer?, from presenter: NSViewController? = nil, begins: Bool = false) -> Bool {
        guard let gifts = MidgarGifts.shared else { return false }
        return show(PassSheetController(GiftDesk(gifts, page: begins ? .form : .giver, offer: offer)), from: presenter)
    }

    #if DEBUG
    /// Shows the page named in `MIDGAR_PASSES_PAGE` (`passes`, `bought`, `send`, `pick`, `invitation`, `gifts`, `give`, or `store` for the portal's store) a moment after launch, so each can be looked at in any app beside `MIDGAR_PASSES_REHEARSAL`. Call it once the first window is up.
    public static func rehearse() {
        guard let page = ProcessInfo.processInfo.environment["MIDGAR_PASSES_PAGE"], !page.isEmpty else { return }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            switch page {
            case "invitation": presentInvitation()
            case "gifts", "give": presentGifts(MidgarOffers.shared?.stock.first(where: \.isGift), begins: page == "give")
            case "bought": await presentAfterPurchase()
            case "send", "pick": standingController().map { _ = presentNextStep(from: $0) }
            case "store":
                guard let host = standingController() else { return }
                Midgar.present(from: host)
                try? await Task.sleep(for: .seconds(1))
                host.presentedViewControllers?.lazy.compactMap { $0 as? MidgarPortalViewController }.first?.enterStore()
            default: present()
            }
        }
    }
    #endif

    /// The page about what somebody sent, while it is on screen, and the link it is about.
    private static var letter: Letter?

    private struct Letter {
        let token: String
        weak var sheet: PassSheetController?
    }

    private static func show(_ sheet: PassSheetController, from presenter: NSViewController?) -> Bool {
        guard let host = presenter ?? standingController(), host.presentedViewControllers?.isEmpty != false else { return false }
        host.presentAsSheet(sheet)
        return true
    }

    /// What the window in front shows, or the app's first window while none is in front, as it is after a link opened the app.
    private static func standingController() -> NSViewController? {
        let window = NSApp.mainWindow ?? NSApp.keyWindow ?? NSApp.orderedWindows.first { $0.isVisible && $0.styleMask.contains(.titled) && !$0.isSheet }
        return window?.contentViewController
    }
}

/// The sheet the pages about passes and gifts stand in. It also opens the Mac's share menu, which has to hang from a view.
@available(macOS 14.0, *)
@MainActor
final class PassSheetController: NSViewController, @preconcurrency NSSharingServicePickerDelegate {
    private let screen: NSView
    private let onShared: () -> Void

    init(_ desk: PassDesk) {
        screen = NSHostingView(rootView: PassScreen(desk: desk))
        onShared = { [weak desk] in desk?.didShare() }
        super.init(nibName: nil, bundle: nil)
        desk.onClose = { [weak self] in self.map { $0.dismiss(nil) } }
        desk.onShare = { [weak self] in self?.share($0) }
    }

    init(_ desk: GiftDesk) {
        screen = NSHostingView(rootView: GiftScreen(desk: desk))
        onShared = { [weak desk] in desk?.didShare() }
        super.init(nibName: nil, bundle: nil)
        desk.onClose = { [weak self] in self.map { $0.dismiss(nil) } }
        desk.onShare = { [weak self] in self?.share($0) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func loadView() {
        view = screen
        view.frame.size = PassScreen.size
        preferredContentSize = PassScreen.size
    }

    private func share(_ link: URL) {
        let picker = NSSharingServicePicker(items: [link])
        picker.delegate = self
        let middle = NSRect(x: view.bounds.midX - 1, y: view.bounds.midY - 1, width: 2, height: 2)
        picker.show(relativeTo: middle, of: view, preferredEdge: .minY)
    }

    func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        if service != nil { onShared() }
    }
}
#endif
