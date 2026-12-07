import MidgarCore
import SwiftUI
#if canImport(UIKit) && os(iOS)
import UIKit
#endif

extension View {
    /// The Midgar sidebar over a SwiftUI app's first screen, on iPhone from iOS 17 (anywhere else it does nothing).
    ///
    /// One sidebar is installed on the window's root view controller; the panel opens over the whole window while
    /// `isAtRoot` is true and nothing is presented, from the left edge by default, since a SwiftUI screen's own
    /// gestures cannot say which swipes they keep. `content` is read whenever the panel comes to rest and whenever this
    /// view updates, so the rows follow the app's state; `standing` marks where the person is. `isOpen` follows the
    /// panel and opens or shuts it when the app changes it, as `MidgarSidebarButton` does. A tap on an item reaches
    /// `onSelect` once the panel is already on its way out; one on a locked item reaches `onLocked`, which offers the
    /// purchase leading with that item. `art` draws a lead's still or the header's picture. An iPad keeps its own
    /// layout (`MidgarSidebar.padRule`).
    public func midgarSidebar(
        content: @escaping @MainActor () -> MidgarSidebarContent,
        standing: String?,
        isAtRoot: Bool,
        configuration: MidgarSidebarConfiguration = MidgarSidebarConfiguration(swipe: .edgeOnly),
        isOpen: Binding<Bool>,
        onSelect: @escaping @MainActor (MidgarSidebarItem) -> Void,
        onLocked: @escaping @MainActor (MidgarSidebarItem) -> Void,
        onHeader: @escaping @MainActor () -> Void = {},
        onFooter: @escaping @MainActor () -> Void = {},
        art: @escaping @MainActor (MidgarSidebarArt) async -> CGImage? = { _ in nil }
    ) -> some View {
        #if canImport(UIKit) && os(iOS)
        modifier(MidgarSidebarHostModifier(inputs: MidgarSidebarHostInputs(
            content: content,
            standing: standing,
            isAtRoot: isAtRoot,
            configuration: configuration,
            isOpen: isOpen,
            onSelect: onSelect,
            onLocked: onLocked,
            onHeader: onHeader,
            onFooter: onFooter,
            art: art
        )))
        #else
        self
        #endif
    }
}

/// The button that opens and shuts a SwiftUI app's sidebar, for the leading end of its first screen's toolbar.
public struct MidgarSidebarButton: View {
    @Binding private var isOpen: Bool

    public init(isOpen: Binding<Bool>) {
        _isOpen = isOpen
    }

    public var body: some View {
        Button {
            MidgarHaptics.shared.selection()
            isOpen.toggle()
        } label: {
            Label(MidgarUIStrings.sidebar, systemImage: "sidebar.leading")
        }
        .accessibilityIdentifier("sidebar.button")
    }
}

#if canImport(UIKit) && os(iOS)
/// What a SwiftUI view hands its sidebar on every update.
struct MidgarSidebarHostInputs {
    var content: @MainActor () -> MidgarSidebarContent
    var standing: String?
    var isAtRoot: Bool
    var configuration: MidgarSidebarConfiguration
    var isOpen: Binding<Bool>
    var onSelect: @MainActor (MidgarSidebarItem) -> Void
    var onLocked: @MainActor (MidgarSidebarItem) -> Void
    var onHeader: @MainActor () -> Void
    var onFooter: @MainActor () -> Void
    var art: @MainActor (MidgarSidebarArt) async -> CGImage?
}

struct MidgarSidebarHostModifier: ViewModifier {
    let inputs: MidgarSidebarHostInputs

    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.background(MidgarSidebarAnchor(inputs: inputs).frame(width: 0, height: 0).accessibilityHidden(true))
        } else {
            content
        }
    }
}

/// A view of no size that finds its window and keeps one sidebar on the window's root view controller.
@available(iOS 17.0, *)
struct MidgarSidebarAnchor: UIViewControllerRepresentable {
    let inputs: MidgarSidebarHostInputs

    func makeCoordinator() -> MidgarSidebarHostCoordinator {
        MidgarSidebarHostCoordinator(inputs: inputs)
    }

    func makeUIViewController(context: Context) -> MidgarSidebarAnchorController {
        MidgarSidebarAnchorController(coordinator: context.coordinator)
    }

    func updateUIViewController(_ controller: MidgarSidebarAnchorController, context: Context) {
        context.coordinator.update(inputs)
    }

    static func dismantleUIViewController(_ controller: MidgarSidebarAnchorController, coordinator: MidgarSidebarHostCoordinator) {
        coordinator.uninstall()
    }
}

/// The anchor's controller: it tells its coordinator when it reaches a window and when that window's width class
/// changes.
@available(iOS 17.0, *)
final class MidgarSidebarAnchorController: UIViewController {
    private let coordinator: MidgarSidebarHostCoordinator

    init(coordinator: MidgarSidebarHostCoordinator) {
        self.coordinator = coordinator
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        let view = MidgarSidebarAnchorView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.onWindow = { [weak self] window in
            DispatchQueue.main.async { self?.coordinator.attach(to: window?.rootViewController) }
        }
        self.view = view
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        registerForTraitChanges([UITraitHorizontalSizeClass.self]) { (self: Self, _: UITraitCollection) in
            self.coordinator.widthChanged()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        coordinator.attach(to: view.window?.rootViewController)
    }
}

/// The anchor's view, which says when it reaches a window, since a container need not pass appearance on.
@available(iOS 17.0, *)
final class MidgarSidebarAnchorView: UIView {
    var onWindow: ((UIWindow?) -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        onWindow?(window)
    }
}

/// The sidebar's delegate for a SwiftUI view: it answers from the view's latest inputs and writes `isOpen` back.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarHostCoordinator: MidgarSidebarDelegate {
    /// The coordinator holding each window root's sidebar, so a view that applies the modifier twice gets one sidebar.
    private static let claims = NSMapTable<UIViewController, MidgarSidebarHostCoordinator>.weakToWeakObjects()

    private var inputs: MidgarSidebarHostInputs
    private var sidebar: MidgarSidebar?
    private weak var root: UIViewController?
    /// What `isOpen` said when this coordinator last acted on it or wrote it, so only the app's own change of it opens
    /// or shuts the panel, never a panel still on its way to where a finger sent it.
    private var knownOpen = false

    init(inputs: MidgarSidebarHostInputs) {
        self.inputs = inputs
        knownOpen = inputs.isOpen.wrappedValue
    }

    func attach(to root: UIViewController?) {
        guard let root, root !== self.root else { return }
        uninstall()
        if let holder = Self.claims.object(forKey: root), holder !== self {
            MidgarLog.error("Sidebar: this window already has one; apply midgarSidebar once, at the app's root", category: .ui)
            return
        }
        let sidebar = MidgarSidebar(host: root, configuration: inputs.configuration)
        sidebar.delegate = self
        sidebar.install()
        Self.claims.setObject(self, forKey: root)
        self.root = root
        self.sidebar = sidebar
        sidebar.warm()
        sidebar.peekWhenDue()
        if knownOpen { sidebar.open() }
        mirror()
    }

    func update(_ inputs: MidgarSidebarHostInputs) {
        let wasAtRoot = self.inputs.isAtRoot
        self.inputs = inputs
        guard let sidebar else { return }
        if wasAtRoot, !inputs.isAtRoot { sidebar.leave() }
        sidebar.reload()
        let wanted = inputs.isOpen.wrappedValue
        guard wanted != knownOpen else { return }
        knownOpen = wanted
        if wanted {
            sidebar.open()
            if !sidebar.headsOpen { mirror() }
        } else {
            sidebar.close()
        }
    }

    func widthChanged() {
        sidebar?.widthChanged()
    }

    func uninstall() {
        sidebar?.uninstall()
        sidebar = nil
        if let root, Self.claims.object(forKey: root) === self {
            Self.claims.removeObject(forKey: root)
        }
        root = nil
    }

    /// Writes where the panel is heading into `isOpen` on the next turn of the run loop, outside SwiftUI's update.
    private func mirror() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let open = sidebar?.headsOpen ?? false
            knownOpen = open
            guard inputs.isOpen.wrappedValue != open else { return }
            inputs.isOpen.wrappedValue = open
        }
    }

    func sidebarContent(_ sidebar: MidgarSidebar) -> MidgarSidebarContent {
        inputs.content()
    }

    func sidebarStandingItem(_ sidebar: MidgarSidebar) -> String? {
        inputs.standing
    }

    func sidebarFront(_ sidebar: MidgarSidebar) -> UIViewController? {
        guard inputs.isAtRoot, let root, root.presentedViewController == nil else { return nil }
        return root
    }

    func sidebar(_ sidebar: MidgarSidebar, didSelect item: MidgarSidebarItem) {
        inputs.onSelect(item)
    }

    func sidebar(_ sidebar: MidgarSidebar, didSelectLocked item: MidgarSidebarItem) {
        inputs.onLocked(item)
    }

    func sidebarDidSelectHeader(_ sidebar: MidgarSidebar) {
        inputs.onHeader()
    }

    func sidebarDidSelectFooter(_ sidebar: MidgarSidebar) {
        inputs.onFooter()
    }

    func sidebarYieldsToSystem(_ sidebar: MidgarSidebar) -> Bool {
        root.map { MidgarSidebar.padRule($0.traitCollection) } ?? false
    }

    func sidebar(_ sidebar: MidgarSidebar, imageFor art: MidgarSidebarArt) async -> UIImage? {
        await inputs.art(art).map { UIImage(cgImage: $0) }
    }

    func sidebarDidOpen(_ sidebar: MidgarSidebar) {
        mirror()
    }

    func sidebarDidClose(_ sidebar: MidgarSidebar) {
        mirror()
    }
}
#endif
