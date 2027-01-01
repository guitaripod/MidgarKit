#if canImport(UIKit) && os(iOS)
import UIKit

/// A moving view of the app's own across the very top of a sidebar: flush with its top edge and both of its sides, behind
/// the head, and melting into what the sidebar stands on at its foot. It is there to be looked at: nothing in it takes a
/// touch and VoiceOver passes it by. It moves with the list as that scrolls and folds into the bar behind the head,
/// under a deeper shade, so the head always stands on the dark.
///
/// The drawer shows it for ``MidgarSidebarContent/canopy``; an app whose wide windows have a sidebar of the system's own
/// lays the same view behind that one's list. The view it holds learns from its `layoutMargins` what the head covers at
/// its top and how much of its foot melts, and does the melting itself, because a mask over something that moves would be
/// drawn off the screen for every frame of it.
@available(iOS 17.0, *)
@MainActor
public final class MidgarSidebarCanopyView: UIView {
    /// Where the canopy stands, in the points of the view it lies in.
    public struct Placement: Equatable, Sendable {
        /// How tall it is at rest.
        public var height: CGFloat
        /// Where the list's first row begins now.
        public var listTop: CGFloat
        /// How far down the head reaches now, which the canopy never leaves bare.
        public var bar: CGFloat

        public init(height: CGFloat, listTop: CGFloat, bar: CGFloat) {
            self.height = height
            self.listTop = listTop
            self.bar = bar
        }
    }

    /// How much of its foot melts away.
    public static let melt: CGFloat = 40

    /// How far below the head it reaches in a sidebar of `size`.
    public static func drop(in size: CGSize) -> CGFloat { min(size.width * 0.42, size.height * 0.2).rounded() }

    /// The app's moving view.
    public var liveView: UIView? {
        didSet {
            guard liveView !== oldValue else { return }
            if oldValue?.superview === self { oldValue?.removeFromSuperview() }
            isHidden = liveView == nil
            liftStatusBar()
            guard let liveView else { return }
            liveView.isUserInteractionEnabled = false
            liveView.insetsLayoutMarginsFromSafeArea = false
            liveView.preservesSuperviewLayoutMargins = false
            insertSubview(liveView, at: 0)
            hang()
        }
    }

    /// Whether the panel is out, even in part.
    var panelShows = false { didSet { liftStatusBar() } }
    /// Whether the clock and icons turn light over it, as they do over the crown.
    var lightsStatusBar = false { didSet { liftStatusBar() } }

    private let statusBar = MidgarStatusBarLift()
    private let shade = CAGradientLayer()
    private var placed: Placement?
    private var margins = UIEdgeInsets.zero

    override public init(frame: CGRect) {
        super.init(frame: frame)
        isHidden = true
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        layer.addSublayer(shade)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override public func didMoveToWindow() {
        super.didMoveToWindow()
        liftStatusBar()
    }

    override public func layoutSubviews() {
        super.layoutSubviews()
        hang()
    }

    /// Stands it where the list and the head are now. A scroll asks for this on every frame, and only moves it.
    public func place(_ placement: Placement) {
        guard placement != placed else { return }
        placed = placement
        hang()
    }

    private func hang() {
        guard let placed, bounds.width > 0, let liveView else { return }
        let least = min(placed.bar + Self.melt, placed.height)
        let foot = min(max(placed.listTop, least), placed.height)
        let fold = placed.height > least ? (placed.height - foot) / (placed.height - least) : 0
        let size = CGSize(width: bounds.width, height: placed.height)
        if liveView.bounds.size != size { liveView.bounds = CGRect(origin: .zero, size: size) }
        liveView.center = CGPoint(x: size.width / 2, y: foot - size.height / 2)
        if fold == 0 { tell(liveView, covered: placed.bar) }
        darken(to: least, fold: fold)
    }

    /// What the head covers is said for the canopy at rest, so nothing in it is laid out again as it folds.
    private func tell(_ view: UIView, covered: CGFloat) {
        let wanted = UIEdgeInsets(top: covered, left: 0, bottom: Self.melt, right: 0)
        guard wanted != margins || view.layoutMargins != wanted else { return }
        margins = wanted
        view.layoutMargins = wanted
    }

    /// The dark the head's words stand on, deeper the more of the picture has come up behind them.
    private func darken(to foot: CGFloat, fold: CGFloat) {
        let deep = MidgarSidebarStyle.canopyShade + (MidgarSidebarStyle.canopyShadeFolded - MidgarSidebarStyle.canopyShade) * fold
        let solid = max(foot - Self.melt * 1.5, 0) / max(foot, 1)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shade.frame = CGRect(x: 0, y: 0, width: bounds.width, height: foot)
        shade.colors = [deep, deep * 0.9, 0].map { UIColor.black.withAlphaComponent($0).cgColor }
        shade.locations = [0, NSNumber(value: Double(solid)), 1]
        CATransaction.commit()
    }

    private func liftStatusBar() {
        statusBar.set(lightsStatusBar && panelShows && liveView != nil, over: window)
    }

    #if DEBUG
    /// Whether the status bar is lit over it now, for tests.
    var liftsStatusBar: Bool { statusBar.isLifted }
    #endif
}
#endif
