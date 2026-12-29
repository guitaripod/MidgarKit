#if canImport(UIKit) && os(iOS)
import MidgarCore
import UIKit

/// An app's sidebar standing in the column of its split view, for the windows wide enough to keep it out: the same panel,
/// lists and pictures as the phone's, from the same delegate, on the glass the system gives the column. The app sets it as
/// the primary column's screen while `sidebarYieldsToSystem` says the window has one, and hears its selections as it hears
/// the phone's: at once, since the column stays.
@available(iOS 17.0, *)
@MainActor
public final class MidgarSidebarColumn: UIViewController {
    private let sidebar: MidgarSidebar
    private var panel: MidgarSidebarPanel?
    private var isShown = false

    public init(of sidebar: MidgarSidebar) {
        self.sidebar = sidebar
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        navigationItem.largeTitleDisplayMode = .never
        sidebar.column = self
        rebuild()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        sidebar.column = self
        isShown = true
        panel?.isShowing = true
        reload()
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        panel?.turnIcon()
        sidebar.delegate?.sidebarDidOpen(sidebar)
        #if DEBUG
        sidebar.runDebugRequest()
        #endif
    }

    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        isShown = false
        panel?.isShowing = false
        sidebar.delegate?.sidebarDidClose(sidebar)
    }

    /// Marks where the person is now, when the app went there by its own hand.
    public func stand() {
        panel?.stand(on: sidebar.delegate?.sidebarStandingItem(sidebar))
    }

    func reload() {
        panel.map(sidebar.refresh)
    }

    /// Builds the panel again, in the theme as it is now.
    func rebuild() {
        guard isViewLoaded else { return }
        panel?.removeFromSuperview()
        let panel = MidgarSidebarPanel(memory: sidebar.memory, purchaseName: sidebar.configuration.purchaseName, ground: .column)
        panel.onSelect = { [weak self] item in self?.tell { $0.sidebar($1, didSelect: item) } }
        panel.onLocked = { [weak self] item in self?.tell { $0.sidebar($1, didSelectLocked: item) } }
        panel.onHeader = { [weak self] in self?.tell { $0.sidebarDidSelectHeader($1) } }
        panel.onFooter = { [weak self] in self?.tell { $0.sidebarDidSelectFooter($1) } }
        sidebar.feed(panel)
        panel.frame = view.bounds
        panel.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(panel)
        panel.isShowing = isShown
        self.panel = panel
        reload()
    }

    /// Hands a tap to the app, then marks where the person ended up: a tap that opened a screen over this one leaves the
    /// mark where it was.
    private func tell(_ tell: (any MidgarSidebarDelegate, MidgarSidebar) -> Void) {
        guard let delegate = sidebar.delegate else { return }
        tell(delegate, sidebar)
        stand()
    }

    #if DEBUG
    /// What `MIDGAR_SIDEBAR` asks of a window whose sidebar already stands: `end` scrolls it to its end, and an item's id
    /// follows that item.
    func debugRun(_ request: String) {
        guard let panel else { return }
        if request == "end" {
            panel.debugScrollToEnd()
        } else if let item = panel.content.item(request) {
            panel.follow(item)
        }
        MidgarLog.notice("Sidebar reads: \(MidgarSidebar.spokenElements(in: panel).joined(separator: " | "))", category: .ui)
    }
    #endif
}
#endif
