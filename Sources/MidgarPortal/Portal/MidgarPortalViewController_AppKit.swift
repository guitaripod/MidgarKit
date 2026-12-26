#if canImport(AppKit) && !canImport(UIKit)
import AppKit
import MidgarOffers
import SwiftUI

/// The sheet's geometry, off the main actor so the AppKit sheet and the SwiftUI sheet work the
/// same numbers out.
enum PortalSheetMetrics {
    static let preferred = CGSize(width: 780, height: 700)

    /// The air the sheet leaves around itself, so it never runs into the bottom of the screen or a
    /// side of it.
    static let screenMargin: CGFloat = 24

    /// A window's title bar and toolbar never take more than this, so a window that has not laid
    /// out yet cannot squeeze the sheet to nothing.
    static let largestChrome: CGFloat = 200

    /// Beneath this the canvas and a card no longer fit; a screen that small gets a sheet running
    /// past an edge instead of a collapsed one.
    static let minimumHeight: CGFloat = 320
    static let minimumWidth: CGFloat = 320

    /// The chrome of a window that cannot be measured, such as one that is not on screen yet.
    static let assumedChrome: CGFloat = 28

    /// The biggest sheet that fits between the title bar of the window it hangs from and the
    /// bottom edge of its screen: a Mac scaled for large text is shorter than the sheet, and the
    /// card's buttons would end up below the screen where no click can reach them.
    static func fittedSize(within visible: CGSize?, chrome: CGFloat) -> CGSize {
        guard let visible, visible.width > 0, visible.height > 0 else { return preferred }
        let available = visible.height - min(max(chrome, 0), largestChrome) - screenMargin
        return CGSize(
            width: min(preferred.width, max(visible.width - screenMargin * 2, minimumWidth)),
            height: min(preferred.height, max(available, minimumHeight))
        )
    }
}

/// The portal as a sheet on macOS: hosts the SwiftUI screen and hands App Store pages and
/// installed apps off to the system.
@MainActor
public final class MidgarPortalViewController: NSViewController {
    private let model: PortalModel
    private let hostingView: NSHostingView<PortalScreen>

    init(config: MidgarConfig) {
        model = PortalModel(config: config)
        hostingView = NSHostingView(rootView: PortalScreen(model: model))
        super.init(nibName: nil, bundle: nil)
        fitSheet(for: nil)
        model.onAction = { [weak self] action in self?.handle(action) }
        model.onWish = { [weak self] in self?.grant($0) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    public override func loadView() {
        hostingView.frame = NSRect(origin: .zero, size: preferredContentSize)
        view = hostingView
    }

    public override func viewWillAppear() {
        super.viewWillAppear()
        model.refreshInstalled()
        fitPresentedSheet()
    }

    public override func viewDidAppear() {
        super.viewDidAppear()
        fitPresentedSheet()
    }

    /// Sizes the sheet to the screen of `window` before it is presented, so the whole portal opens
    /// instead of a sheet whose card hangs off the bottom of a scaled-up display.
    public func fitSheet(for window: NSWindow?) {
        let visible = (window?.screen ?? NSScreen.main)?.visibleFrame.size
        let size = PortalSheetMetrics.fittedSize(within: visible, chrome: Self.chromeHeight(of: window))
        preferredContentSize = size
        hostingView.frame = NSRect(origin: .zero, size: size)
    }

    /// How much of a window's height its title bar and toolbar take, which is how far down the
    /// sheet's top sits from the top of the screen.
    static func chromeHeight(of window: NSWindow?) -> CGFloat {
        guard let window, window.frame.height > 0 else { return PortalSheetMetrics.assumedChrome }
        let content = window.contentLayoutRect.height
        guard content > 0 else { return PortalSheetMetrics.assumedChrome }
        return window.frame.height - content
    }

    /// Shrinks a sheet that was already presented to fit its screen, keeping its top edge where
    /// the title bar put it. Hosts that set their own size go through here.
    private func fitPresentedSheet() {
        guard let window = view.window, let screen = window.screen else { return }
        let frame = window.frame
        let visible = screen.visibleFrame
        guard frame.height > 0 else { return }
        let height = min(frame.height, max(frame.maxY - visible.minY - PortalSheetMetrics.screenMargin, 1))
        let width = min(frame.width, visible.width - PortalSheetMetrics.screenMargin * 2)
        guard height > 0, width > 0, height < frame.height || width < frame.width else { return }
        preferredContentSize = NSSize(width: width, height: height)
        window.setFrame(
            NSRect(x: frame.midX - width / 2, y: frame.maxY - height, width: width, height: height),
            display: true
        )
    }

    /// Opens the store once there is something in it.
    func enterStore() {
        model.enterStore()
    }

    private func grant(_ wish: StoreRoomWish) {
        switch wish {
        case .app(let app):
            model.perform(model.action(for: app))
        case .gifts(let offer):
            offer.map { MidgarOffers.shared?.didOpen($0, at: .store) }
            if #available(macOS 14.0, *) { MidgarPassDoor.presentGifts(offer, from: self) }
        case .passes:
            if #available(macOS 14.0, *) { MidgarPassDoor.present(from: self) }
        case .nextPass:
            if #available(macOS 14.0, *) { MidgarPassDoor.presentNextStep(from: self) }
        case .offer(let offer):
            model.open(offer) { [weak self] in self?.showPlans(for: $0) }
        }
    }

    /// The offer is sold on the app's own paywall, which opens once the portal's sheet has gone.
    private func showPlans(for offer: MidgarOffer) {
        guard let openPlans = MidgarOffers.openPlans else { return }
        let sheet = view.window
        handle(.close)
        Task {
            for _ in 0..<40 where sheet?.isVisible == true { try? await Task.sleep(for: .milliseconds(25)) }
            openPlans(offer)
        }
    }

    private func handle(_ action: PortalAction) {
        switch action {
        case .close:
            if presentingViewController != nil { presentingViewController?.dismiss(self) } else { view.window?.close() }
        case .developerPage:
            NSWorkspace.shared.open(PortalModel.developerURL)
        case .showProduct(let app), .openStore(let app), .share(let app):
            model.recordTap(app)
            NSWorkspace.shared.open(app.storeURL)
        case .launch(let app):
            model.recordTap(app)
            model.recordLaunch(app)
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleId) {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            }
        }
    }
}
#endif
