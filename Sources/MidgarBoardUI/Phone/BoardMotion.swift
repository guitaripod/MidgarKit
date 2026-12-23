#if os(iOS) || os(visionOS)
import UIKit

/// How the board moves: gently, and only by fading for people who asked for less motion.
@MainActor
enum BoardMotion {
    static var isReduced: Bool {
        UIAccessibility.isReduceMotionEnabled
    }

    /// Lets what stands in a view fade into what the change puts there. It is a fade of the layer and not one of UIKit's transitions, which lay the whole page out inside their own animation, so that everything on it would move twice.
    static func exchange(in view: UIView, _ change: () -> Void) {
        if view.window != nil, UIView.areAnimationsEnabled {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.2
            view.layer.add(fade, forKey: "exchange")
        }
        change()
    }

    /// Lets a view fade in where it is.
    static func appear(_ view: UIView) {
        view.alpha = 0
        UIView.animate(withDuration: 0.25, delay: 0, options: [.allowUserInteraction]) { view.alpha = 1 }
    }

    /// Lets things that made room for each other move to their new places; under Reduce Motion they are there at once.
    static func settle(_ change: @escaping @MainActor () -> Void) {
        guard !isReduced else {
            return change()
        }
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState]) { change() }
    }

    /// Lets what already stands in some stacks move from where it is to where a change puts it, while what the change adds comes in at its place. A view that was never laid out would fly there from the corner.
    /// - Parameter scroll: What the stacks scroll in. Where a page got shorter it has to scroll back, which it does along with the rest. Otherwise it is left alone, for setting its place would stop it under a finger.
    static func rearrange(_ stacks: [UIStackView], in page: UIView, scroll: UIScrollView, _ change: () -> Void) {
        let seen = stacks.filter { $0.superview?.isHidden == false }
        let before = views(in: seen).map { (view: $0, center: $0.center, bounds: $0.bounds) }
        let start = scroll.contentOffset
        change()
        guard page.window != nil else {
            return
        }
        UIView.performWithoutAnimation { page.layoutIfNeeded() }
        let old = Set(before.map(\.view))
        views(in: seen).filter { !old.contains($0) }.forEach { enter($0) }
        guard !isReduced else {
            return
        }
        let moved = before.filter { !$0.view.isHidden && $0.view.superview != nil && isElsewhere($0.view, than: $0.center, $0.bounds) }
        let after = moved.map { (view: $0.view, center: $0.view.center, bounds: $0.view.bounds) }
        let stop = scroll.contentOffset
        let isScrolledBack = start != stop
        guard !moved.isEmpty || isScrolledBack else {
            return
        }
        UIView.performWithoutAnimation {
            put(moved)
            if isScrolledBack {
                scroll.contentOffset = start
            }
        }
        settle {
            put(after)
            if isScrolledBack {
                scroll.contentOffset = stop
            }
        }
    }

    private static func views(in stacks: [UIStackView]) -> [UIView] {
        stacks.flatMap(\.arrangedSubviews).filter { !$0.isHidden }
    }

    /// Whether a view is so far from where it was that one can see it.
    private static func isElsewhere(_ view: UIView, than center: CGPoint, _ bounds: CGRect) -> Bool {
        let ways = [view.center.x - center.x, view.center.y - center.y, view.bounds.width - bounds.width, view.bounds.height - bounds.height]
        return ways.contains { abs($0) > 0.1 }
    }

    private static func put(_ places: [(view: UIView, center: CGPoint, bounds: CGRect)]) {
        for place in places {
            place.view.center = place.center
            place.view.bounds = place.bounds
        }
    }

    /// Lets a view come in from a little below its place.
    static func enter(_ view: UIView, after delay: TimeInterval = 0) {
        view.alpha = 0
        view.transform = isReduced ? .identity : CGAffineTransform(translationX: 0, y: 14)
        UIView.animate(withDuration: isReduced ? 0.25 : 0.45, delay: delay, usingSpringWithDamping: 0.85, initialSpringVelocity: 0, options: [.allowUserInteraction]) {
            view.alpha = 1
            view.transform = .identity
        }
    }
}

/// Goes from the first screen to the conversation just begun by fading. The place to write is the same on both, so it seems to stay where it is while everything above it changes.
final class BoardFade: NSObject, UIViewControllerAnimatedTransitioning {
    func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval {
        0.32
    }

    func animateTransition(using transitionContext: any UIViewControllerContextTransitioning) {
        guard let next = transitionContext.view(forKey: .to), let page = transitionContext.viewController(forKey: .to) else {
            transitionContext.completeTransition(false)
            return
        }
        next.frame = transitionContext.finalFrame(for: page)
        next.alpha = 0
        transitionContext.containerView.addSubview(next)
        UIView.animate(withDuration: transitionDuration(using: transitionContext), delay: 0, options: [.curveEaseInOut]) {
            next.alpha = 1
        } completion: { _ in
            transitionContext.completeTransition(!transitionContext.transitionWasCancelled)
        }
    }
}
#endif
