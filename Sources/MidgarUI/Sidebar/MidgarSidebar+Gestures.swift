#if canImport(UIKit) && os(iOS)
import MidgarCore
import UIKit

@available(iOS 17.0, *)
extension MidgarSidebar: UIGestureRecognizerDelegate {
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if isShown { return true }
        guard canOpen, let root = front?.view, let view = touch.view, view.isDescendant(of: root) else { return false }
        touched = view
        return true
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let recognizer = gestureRecognizer as? UIPanGestureRecognizer, let view = host?.view else { return false }
        let swipe = isShown ? .edgeAndContent : (delegate?.sidebarSwipe(self) ?? configuration.swipe)
        if recognizer === edgePan { return !isShown && swipe != .none && canOpen }
        let velocity = recognizer.velocity(in: view)
        guard abs(velocity.x) > abs(velocity.y) else { return false }
        if isShown { return headsOpen || velocity.x > 0 }
        return swipe == .edgeAndContent && canOpen && velocity.x > 0 && !keepsTheSwipe(touched)
    }

    /// A rail already at its left end has nowhere to go under a swipe to the right, so it waits to see whether the swipe
    /// is the sidebar's; a swipe the other way fails here at once and the rail scrolls as it always has.
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === pan, !isShown, canOpen, let rail = otherGestureRecognizer.view as? UIScrollView,
              otherGestureRecognizer === rail.panGestureRecognizer, let root = front?.view, rail.isDescendant(of: root) else { return false }
        return rail.scrollsSideways && rail.isAtLeftEnd
    }

    /// Whether something under the finger scrolls back toward the left, or follows a finger sideways itself, and so
    /// keeps the swipe.
    private func keepsTheSwipe(_ view: UIView?) -> Bool {
        var current = view
        let root = front?.view
        while let candidate = current, candidate !== root {
            if let scroller = candidate as? UIScrollView, scroller.scrollsSideways, !scroller.isAtLeftEnd { return true }
            if candidate is UISlider || candidate is UISwitch { return true }
            if delegate?.sidebar(self, keepsSwipeAt: candidate) == true { return true }
            current = candidate.superview
        }
        return false
    }
}

@available(iOS 17.0, *)
private extension UIScrollView {
    /// Whether there is more across than fits, so a sideways swipe scrolls it.
    var scrollsSideways: Bool {
        isScrollEnabled && contentSize.width + adjustedContentInset.left + adjustedContentInset.right > bounds.width + 0.5
    }

    var isAtLeftEnd: Bool {
        contentOffset.x <= -adjustedContentInset.left + 1
    }
}

@available(iOS 17.0, *)
extension MidgarSidebar {
    /// Shows someone who has never opened the sidebar that there is one: once the first screen has rested in front for
    /// a moment, the panel comes a little way out, waits and goes back. It waits its turn behind anything over the
    /// screen, a finger on it or a screen still loading, and gives up for this visit after half a minute.
    public func peekWhenDue() {
        guard memory.owesFirstLook, peekWait == nil, isAvailable else { return }
        peekWait = Task { [weak self] in
            for _ in 0..<MidgarSidebarStyle.peekTries {
                try? await Task.sleep(for: .seconds(MidgarSidebarStyle.peekPause))
                guard !Task.isCancelled, let self, memory.owesFirstLook else { break }
                guard canPeek else { continue }
                peek(remembering: true)
                break
            }
            self?.peekWait = nil
        }
    }

    /// The first screen is at rest in front, ready by the app's word, and the person sees motion and the screen.
    private var canPeek: Bool {
        guard canOpen, !isShown, !UIAccessibility.isReduceMotionEnabled, !UIAccessibility.isVoiceOverRunning,
              host?.view.window?.windowScene?.activationState == .foregroundActive else { return false }
        return delegate?.sidebarCanPeek(self) ?? false
    }

    /// Brings the panel out as far as shows it is there and sends it back after a moment. Touches beside it still reach
    /// the screen, and a finger on it takes it like any other time; while it is out, what shows of it can be reached by
    /// Switch Control and Voice Control too, without the screen being closed off to them.
    func peek(remembering: Bool) {
        let overlay = bringUp()
        halt()
        overlay.accessibilityElementsHidden = false
        if remembering { memory.found() }
        MidgarLog.notice("Sidebar: the first look, a peek of the panel", category: .ui)
        let target = overlay.place(showing: MidgarSidebarStyle.peekShare)
        let spring = UISpringTimingParameters(duration: MidgarSidebarStyle.peekOut, bounce: MidgarSidebarStyle.peekBounce)
        let animator = UIViewPropertyAnimator(duration: MidgarSidebarStyle.peekOut, timingParameters: spring)
        animator.addAnimations { overlay.place = target }
        animator.addCompletion { [weak self, weak animator] position in
            guard position == .end, let self, self.animator === animator else { return }
            self.animator = nil
        }
        place = target
        self.animator = animator
        animator.startAnimation()
        let stay = configuration.peekStay ?? MidgarSidebarStyle.peekStay
        peekReturn = Task { [weak self] in
            try? await Task.sleep(for: .seconds(MidgarFilmPace.stretched(MidgarSidebarStyle.peekOut + stay)))
            guard !Task.isCancelled, let self, !isDragging, !headsOpen else { return }
            settle(open: false, velocity: 0)
        }
    }

    /// A touch on a panel in flight holds it there.
    func caught() {
        guard animator?.state == .active else { return }
        halt()
    }

    /// A touch that held the panel and then lifted without dragging it sends it on to where it was going.
    func letGo() {
        guard !isDragging, animator == nil, isShown, place != (headsOpen ? 1 : 0) else { return }
        settle(open: headsOpen, velocity: 0)
    }
}
#endif
