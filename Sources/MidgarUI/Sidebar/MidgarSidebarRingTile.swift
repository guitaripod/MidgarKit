#if canImport(UIKit) && os(iOS)
import MidgarStage
import UIKit

/// The person's ring of light on a dark tile of its own, since light needs dark behind it in either appearance. It turns slowly while the panel shows, is one still picture under Reduce Motion or in Low Power Mode, and is made only once a card has a ring to show.
@available(iOS 17.0, *)
final class MidgarSidebarRingTile: UIView, MidgarSidebarMover {
    private var ring: MidgarRingView?
    private weak var panel: MidgarSidebarPanel?

    init() {
        super.init(frame: .zero)
        isHidden = true
        clipsToBounds = true
        backgroundColor = MidgarSidebarStyle.ringGround
        layer.cornerRadius = MidgarSidebarStyle.ringTileRadius
        layer.cornerCurve = .continuous
        accessibilityElementsHidden = true
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: MidgarSidebarStyle.ringTileSide),
            heightAnchor.constraint(equalToConstant: MidgarSidebarStyle.ringTileSide),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Shows `look`'s ring, or takes the tile out of the card.
    func show(_ look: MidgarRingLook?) {
        isHidden = look == nil
        if let look {
            if let ring {
                ring.look = look
            } else {
                raise(look)
            }
        }
        settle()
    }

    private func raise(_ look: MidgarRingLook) {
        let ring = MidgarRingView(label: "Sidebar ring", look: look, isAmbient: true)
        ring.isOutOfSight = true
        ring.frame = bounds
        ring.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(ring)
        self.ring = ring
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        panel?.forget(self)
        panel = window == nil ? nil : enclosingPanel()
        panel?.watch(self)
        settle()
    }

    func settle() {
        ring?.isOutOfSight = isHidden || window == nil || panel?.isShowing != true
    }

    #if DEBUG
    /// Whether the ring turns now, for tests.
    var turns: Bool { ring.map { !$0.isOutOfSight } ?? false }
    #endif
}
#endif
