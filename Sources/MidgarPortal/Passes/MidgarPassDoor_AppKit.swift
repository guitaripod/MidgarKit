#if canImport(AppKit) && !canImport(UIKit)
import AppKit
import MidgarOffers
import SwiftUI

/// The way into passes for an app on the Mac: a button for its settings, a sheet after a purchase, and the answer to a link somebody sent.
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
        return show(PassDesk(passes, page: .owner), from: presenter)
    }

    /// Shows an owner the next step with their passes: the friend to send one to, or the app that waits to be picked.
    @discardableResult
    static func presentNextStep(from presenter: NSViewController) -> Bool {
        guard let passes = MidgarPasses.shared, passes.standing.isWorthShowing else { return false }
        let page: PassDesk.Page = passes.standing.ready.first.map { .pick($0) } ?? (passes.standing.left > 0 ? .send : .owner)
        return show(PassDesk(passes, page: page), from: presenter)
    }

    /// Shows a buyer what came with the app, once their purchase is known. It waits a few seconds for that at most, and shows nothing when no passes came of it.
    @discardableResult
    public static func presentAfterPurchase(from presenter: NSViewController? = nil) async -> Bool {
        guard let passes = MidgarPasses.shared, passes.isOn else { return false }
        for _ in 0..<20 where !passes.standing.owns {
            try? await Task.sleep(for: .milliseconds(250))
        }
        guard passes.standing.left > 0, passes.standing.isWorthShowing else { return false }
        return show(PassDesk(passes, page: .owner, isAfterPurchase: true), from: presenter)
    }

    /// Takes a link that opened the app. True when it was a pass of this app, whose page then shows.
    @discardableResult
    public static func open(_ url: URL, from presenter: NSViewController? = nil) -> Bool {
        guard let passes = MidgarPasses.shared, passes.receive(url) else { return false }
        presentInvitation(from: presenter)
        return true
    }

    /// Shows the pass somebody sent, if one waits for an answer, and does nothing while it is on screen already. An app calls it whenever it comes to the front.
    @discardableResult
    public static func presentInvitation(from presenter: NSViewController? = nil) -> Bool {
        guard let passes = MidgarPasses.shared, let invitation = passes.invitation else { return false }
        if let letter, letter.view.window != nil {
            if case .invitation(let shown) = letter.desk.page, shown.token == invitation.token { return true }
            letter.dismiss(nil)
        }
        let isShown = show(PassDesk(passes, page: .invitation(invitation)), from: presenter)
        return isShown
    }

    #if DEBUG
    /// Shows the page named in `MIDGAR_PASSES_PAGE` (`passes`, `bought`, `send`, `pick`, `invitation`, or `store` for the portal's store) a moment after launch, so each can be looked at in any app beside `MIDGAR_PASSES_REHEARSAL`. Call it once the first window is up.
    public static func rehearse() {
        guard let page = ProcessInfo.processInfo.environment["MIDGAR_PASSES_PAGE"], !page.isEmpty else { return }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            switch page {
            case "invitation": presentInvitation()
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

    /// The page about the pass somebody sent, while it is on screen.
    private static weak var letter: PassSheetController?

    private static func show(_ desk: PassDesk, from presenter: NSViewController?) -> Bool {
        guard let host = presenter ?? standingController(), host.presentedViewControllers?.isEmpty != false else { return false }
        let sheet = PassSheetController(desk)
        if case .invitation = desk.page { letter = sheet }
        host.presentAsSheet(sheet)
        return true
    }

    /// What the window in front shows, or the app's first window while none is in front, as it is after a link opened the app.
    private static func standingController() -> NSViewController? {
        let window = NSApp.mainWindow ?? NSApp.keyWindow ?? NSApp.orderedWindows.first { $0.isVisible && $0.styleMask.contains(.titled) && !$0.isSheet }
        return window?.contentViewController
    }
}

/// The sheet the pass pages stand in. It also opens the Mac's share menu, which has to hang from a view.
@available(macOS 14.0, *)
@MainActor
final class PassSheetController: NSViewController, @preconcurrency NSSharingServicePickerDelegate {
    let desk: PassDesk

    init(_ desk: PassDesk) {
        self.desk = desk
        super.init(nibName: nil, bundle: nil)
        preferredContentSize = PassScreen.size
        desk.onClose = { [weak self] in self.map { $0.dismiss(nil) } }
        desk.onShare = { [weak self] in self?.share($0) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func loadView() {
        view = NSHostingView(rootView: PassScreen(desk: desk))
        view.frame.size = PassScreen.size
    }

    private func share(_ link: URL) {
        let picker = NSSharingServicePicker(items: [link])
        picker.delegate = self
        let middle = NSRect(x: view.bounds.midX - 1, y: view.bounds.midY - 1, width: 2, height: 2)
        picker.show(relativeTo: middle, of: view, preferredEdge: .minY)
    }

    func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        if service != nil { desk.didShare() }
    }
}
#endif
