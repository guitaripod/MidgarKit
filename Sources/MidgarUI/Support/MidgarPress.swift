import Foundation

/// The press and pointer hints every tappable surface in a Midgar app gives: a card sinks a little while a finger
/// holds it and springs back on release, and it lifts under an iPad or Mac pointer. Reduce Motion keeps it still.
public enum MidgarPress {
    /// How far a held surface shrinks.
    public static let pressedScale: CGFloat = 0.96
}

#if canImport(UIKit) && !os(tvOS) && !os(watchOS)
import UIKit
import UIKit.UIGestureRecognizerSubclass

extension UIView {
    /// Sinks the view slightly while `pressed` and springs it back when released; Reduce Motion keeps it still.
    /// A cell calls it on its content view from `isHighlighted` or its configuration update, a control from its own
    /// `isHighlighted`.
    public func midgarShowsPress(_ pressed: Bool) {
        let target = pressed && !UIAccessibility.isReduceMotionEnabled
            ? CGAffineTransform(scaleX: MidgarPress.pressedScale, y: MidgarPress.pressedScale)
            : .identity
        guard transform != target else { return }
        UIView.animate(
            withDuration: pressed ? 0.18 : 0.42,
            delay: 0,
            usingSpringWithDamping: pressed ? 1 : 0.55,
            initialSpringVelocity: 0,
            options: [.allowUserInteraction, .beginFromCurrentState]
        ) {
            self.transform = target
        }
    }

    /// Lifts the view under an iPad or Mac pointer, shaped as a rounded rectangle with `cornerRadius`, or as a
    /// capsule when it is nil.
    public func midgarLiftsOnHover(cornerRadius: CGFloat? = nil) {
        guard #available(iOS 17, visionOS 1, *) else { return }
        let shape: UIShape = cornerRadius.map { .rect(cornerRadius: $0) } ?? .capsule
        hoverStyle = UIHoverStyle(effect: .lift, shape: shape)
    }

    /// Gives a view that answers a tap through a gesture recognizer the hints a control has: it sinks while a finger
    /// holds it and lifts under a pointer. Its own tap still fires, and a scroll that takes the touch releases it.
    public func midgarPressable(cornerRadius: CGFloat? = nil) {
        if !(gestureRecognizers ?? []).contains(where: { $0 is MidgarPressTracker }) {
            addGestureRecognizer(MidgarPressTracker())
        }
        midgarLiftsOnHover(cornerRadius: cornerRadius)
    }
}

/// Sinks its view while a finger rests on it without ever claiming the touch: it never recognizes, so the view's
/// tap, a scroll or a swipe that wins the touch fails it, and failing springs the view back.
final class MidgarPressTracker: UIGestureRecognizer {
    /// How far a finger may wander outside the view before the press lets go, as a button allows.
    private static let slop: CGFloat = 24

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        view?.midgarShowsPress(true)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        guard let view, let touch = touches.first else { return }
        let reach = view.bounds.insetBy(dx: -Self.slop, dy: -Self.slop)
        if !reach.contains(touch.location(in: view)) { state = .failed }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        state = .failed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        state = .failed
    }

    override func reset() {
        super.reset()
        view?.midgarShowsPress(false)
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
        false
    }
}
#endif
