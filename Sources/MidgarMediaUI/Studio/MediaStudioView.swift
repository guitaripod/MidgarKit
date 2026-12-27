#if os(iOS)
import MidgarMedia
import MidgarUI
import UIKit

/// A whole screen to make pictures on: the stage under everything, and over its foot the shelf and a row of the app's own
/// for what stands there. The app says how much of the edges its bars cover, and every part finds its place in the rest.
///
/// In a window with no height to give, the shelf stands up along the trailing edge, and the picture has what it took.
public final class MediaStudioView: UIView {
    public let stage: MediaStageView
    public let shelf: MediaShelfView

    /// What the app's own bars take at each edge, the safe area included.
    public var covered = UIEdgeInsets.zero { didSet { if covered != oldValue { setNeedsLayout() } } }

    /// Somebody writes, with a keyboard under it all: a picture may go further behind what stands at the foot, so it
    /// does not move as the keyboard comes up.
    public var isWriting = false { didSet { if isWriting != oldValue { setNeedsLayout() } } }

    /// What can be done with the picture that stands there. It is as wide as it needs to be and stands over the shelf.
    public var actions: UIView? {
        didSet {
            guard actions !== oldValue else { return }
            oldValue?.removeFromSuperview()
            if let actions {
                actions.isHidden = !showsActions
                insertSubview(actions, aboveSubview: stage)
            }
            setNeedsLayout()
        }
    }

    public var showsActions = false {
        didSet {
            guard showsActions != oldValue else { return }
            show(actions, showsActions)
            setNeedsLayout()
        }
    }

    /// Under this much clear height the shelf goes to the side.
    private static let lowRoom: CGFloat = 330
    private static let gap: CGFloat = 8
    private static let widestActions: CGFloat = 460
    /// More than this at a side is a sidebar. A picture goes behind a camera, and stops at a sidebar.
    private static let widestCutout: CGFloat = 90
    /// How much of a picture's height may lie behind the shelf and the row over it.
    private static let hiddenResting = 0.22
    private static let hiddenWriting = 0.45

    public init(
        look: @autoclosure @escaping () -> MediaStageLook, furniture: any MediaStageFurniture,
        haptics: any MediaHapticPlaying = MediaHaptics.shared
    ) {
        stage = MediaStageView(look: look(), furniture: furniture, haptics: haptics)
        shelf = MediaShelfView(look: look())
        super.init(frame: .zero)
        shelf.isHidden = true
        addSubview(stage)
        addSubview(shelf)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not available") }

    /// Shows a stage and the shelf that belongs to it. A shelf of one thing that is on the stage already says nothing.
    public func show(_ state: MediaStageState, shelf items: [MediaShelfItem], picked: String?) {
        shelf.show(items, picked: picked)
        let isWanted = items.count > 1 || (items.first.map { $0.id != picked } ?? false)
        if shelf.isHidden == isWanted {
            show(shelf, isWanted)
            setNeedsLayout()
        }
        stage.apply(state)
        layoutIfNeeded()
    }

    private func show(_ part: UIView?, _ isShown: Bool) {
        guard let part else { return }
        let isMoving = window != nil && !UIAccessibility.isReduceMotionEnabled
        guard isShown != !part.isHidden || part.layer.animationKeys()?.isEmpty == false else { return }
        part.isHidden = !isShown
        guard isShown, isMoving else { return }
        part.layer.opacity = 0
        part.layer.glide("opacity", to: Float(1), in: 0.24)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        stage.frame = bounds
        guard bounds.width > 0, bounds.height > 0 else { return }
        var clear = bounds.inset(by: covered)
        let isLow = clear.height < Self.lowRoom && clear.width > clear.height
        shelf.isUpright = isLow
        if !shelf.isHidden { clear = placeShelf(in: clear, isLow: isLow) }
        if let actions, !actions.isHidden { clear = place(actions, in: clear, isLow: isLow) }
        let open = open
        let reach = CGRect(x: open.minX, y: 0, width: open.width, height: max(bounds.height - covered.bottom, 1))
        stage.opening = MediaOpening(
            clear: MediaRect(clear), reach: MediaRect(reach), hidden: isWriting ? Self.hiddenWriting : Self.hiddenResting)
    }

    /// The screen without what a sidebar takes of it.
    private var open: CGRect {
        let sides = [covered.left, covered.right].map { $0 > Self.widestCutout ? $0 : 0 }
        return bounds.inset(by: UIEdgeInsets(top: 0, left: sides[0], bottom: 0, right: sides[1]))
    }

    private func placeShelf(in clear: CGRect, isLow: Bool) -> CGRect {
        guard isLow else {
            shelf.frame = CGRect(
                x: open.minX, y: clear.maxY - MediaShelfView.height, width: open.width, height: MediaShelfView.height)
            return clear.inset(by: UIEdgeInsets(top: 0, left: 0, bottom: MediaShelfView.height + Self.gap, right: 0))
        }
        let width = MediaShelfView.height
        let isMirrored = effectiveUserInterfaceLayoutDirection == .rightToLeft
        shelf.frame = CGRect(x: isMirrored ? clear.minX : clear.maxX - width, y: clear.minY, width: width, height: clear.height)
        return isMirrored
            ? clear.inset(by: UIEdgeInsets(top: 0, left: width + Self.gap, bottom: 0, right: 0))
            : clear.inset(by: UIEdgeInsets(top: 0, left: 0, bottom: 0, right: width + Self.gap))
    }

    private func place(_ actions: UIView, in clear: CGRect, isLow: Bool) -> CGRect {
        let room = min(clear.width - 32, Self.widestActions)
        let size = actions.systemLayoutSizeFitting(
            CGSize(width: room, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
        actions.frame = CGRect(
            x: (clear.midX - room / 2).rounded(), y: (clear.maxY - size.height - Self.gap).rounded(), width: room, height: size.height)
        return clear.inset(by: UIEdgeInsets(top: 0, left: 0, bottom: size.height + 2 * Self.gap, right: 0))
    }
}
#endif
