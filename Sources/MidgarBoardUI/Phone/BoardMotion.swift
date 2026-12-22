#if os(iOS) || os(visionOS)
import UIKit

/// How the board moves: gently, and only by fading for people who asked for less motion.
@MainActor
enum BoardMotion {
    static var isReduced: Bool {
        UIAccessibility.isReduceMotionEnabled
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
