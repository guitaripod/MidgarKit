#if canImport(UIKit) && os(iOS)
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// What the sidebar puts over the window: a shade over everything else, which a tap shuts the sidebar from, and the
/// panel. `place` runs from 0, the panel out of sight past the leading edge (the left one, or the right one in a
/// right-to-left language), to 1, the panel at rest inside it.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarOverlayView: UIView {
    let panel: MidgarSidebarPanel
    let touchWatch = MidgarSidebarTouchWatch()
    var onDismiss: (() -> Void)?

    private let shade = UIControl()

    /// Whether a tap beside the panel shuts it. While the panel only peeks, or is on its way out, a touch beside it goes
    /// to what is under it instead.
    var takesTapsBeside = false {
        didSet { shade.isUserInteractionEnabled = takesTapsBeside }
    }

    var place: CGFloat = 0 {
        didSet { arrange() }
    }

    /// +1 where the panel comes in from the left edge, -1 where it comes in from the right, in a right-to-left language.
    var forward: CGFloat {
        effectiveUserInterfaceLayoutDirection == .rightToLeft ? -1 : 1
    }

    /// How far the panel moves between shut and open.
    var travel: CGFloat {
        panel.bounds.width + MidgarSidebarStyle.gap + MidgarSidebarStyle.hidingRoom
    }

    init(frame: CGRect, memory: MidgarSidebarMemory, purchaseName: String?) {
        panel = MidgarSidebarPanel(memory: memory, purchaseName: purchaseName)
        super.init(frame: frame)
        shade.backgroundColor = .black
        shade.isUserInteractionEnabled = false
        shade.addAction(UIAction { [weak self] _ in self?.onDismiss?() }, for: .touchUpInside)
        shade.isAccessibilityElement = true
        shade.accessibilityTraits = .button
        shade.accessibilityLabel = MidgarUIStrings.closeSidebar
        shade.accessibilityIdentifier = "sidebar.close"
        addSubview(shade)
        panel.accessibilityContainerType = .semanticGroup
        panel.accessibilityLabel = MidgarUIStrings.sidebar
        addSubview(panel)
        accessibilityElements = [panel, shade]
        touchWatch.cancelsTouchesInView = false
        touchWatch.delaysTouchesEnded = false
        addGestureRecognizer(touchWatch)
        registerForTraitChanges([UITraitLayoutDirection.self]) { (overlay: MidgarSidebarOverlayView, _: UITraitCollection) in
            overlay.setNeedsLayout()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// The place at which `share` of the panel's width shows.
    func place(showing share: CGFloat) -> CGFloat {
        (panel.bounds.width * share + MidgarSidebarStyle.hidingRoom) / max(travel, 1)
    }

    /// Only the panel and, while it takes taps, the shade take a touch: anywhere else it falls through to the window.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }

    /// The panel is as wide as it is on an upright phone plus whatever the screen's own edge takes from it on its side,
    /// so its rows have the same room beside a camera housing. It floats inside the leading edge.
    override func layoutSubviews() {
        super.layoutSubviews()
        shade.frame = bounds
        let gap = MidgarSidebarStyle.gap
        let edge = forward > 0 ? safeAreaInsets.left : safeAreaInsets.right
        let width = min(MidgarSidebarStyle.widest + edge, bounds.width - MidgarSidebarStyle.beside)
        let height = bounds.height - gap * 2
        panel.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        panel.center = CGPoint(x: forward > 0 ? gap + width / 2 : bounds.width - gap - width / 2, y: bounds.midY)
        arrange()
    }

    private func arrange() {
        panel.transform = CGAffineTransform(translationX: (place - 1) * travel * forward, y: 0)
        panel.isShowing = place > 0
        shade.alpha = min(max(place, 0), 1) * MidgarSidebarStyle.deepestShade
    }

    override func accessibilityPerformEscape() -> Bool {
        onDismiss?()
        return true
    }

    /// The open panel holds the keyboard, so a hardware keyboard's Escape shuts it as VoiceOver's escape does.
    override var canBecomeFirstResponder: Bool {
        true
    }

    override var keyCommands: [UIKeyCommand]? {
        let escape = UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(escapePressed))
        escape.wantsPriorityOverSystemBehavior = true
        return [escape]
    }

    @objc private func escapePressed() {
        onDismiss?()
    }
}

/// Tells when a finger comes down and when it lifts, without ever taking the touch from what is under it.
@available(iOS 17.0, *)
final class MidgarSidebarTouchWatch: UIGestureRecognizer {
    var onDown: (() -> Void)?
    var onUp: (() -> Void)?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        onDown?()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        finish()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        finish()
    }

    private func finish() {
        state = .failed
        onUp?()
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
}
#endif
