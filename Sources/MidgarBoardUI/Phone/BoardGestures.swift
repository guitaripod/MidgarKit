#if os(iOS) || os(visionOS)
import MidgarUI
import UIKit

/// Answers a message by pulling it aside, and puts a heart on it by tapping it twice. One recognizer of each serves the whole page, so a long conversation costs no more than a short one.
///
/// A message goes toward the side a page goes back *from*, because the other way is the system's own swipe back.
@MainActor
final class BoardGestures: NSObject {
    /// How far a message has to come along before letting go answers it, and how far it goes at most.
    static let threshold: CGFloat = 48
    static let reach: CGFloat = 76

    private let page: UIView
    private let pile: UIView
    private let onReply: (BoardBubbleView) -> Void
    private let onHeart: (BoardBubbleView) -> Void
    private let arrow: UIImageView
    private var pulled: BoardBubbleView?
    private var isFar = false
    private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(panned))
    private lazy var doubleTap = UITapGestureRecognizer(target: self, action: #selector(tappedTwice))

    init(scroll: UIScrollView, pile: UIView, tint: UIColor, onReply: @escaping (BoardBubbleView) -> Void, onHeart: @escaping (BoardBubbleView) -> Void) {
        page = scroll
        self.pile = pile
        self.onReply = onReply
        self.onHeart = onHeart
        arrow = UIImageView(image: UIImage(systemName: "arrowshape.turn.up.left.fill"))
        super.init()
        arrow.tintColor = tint
        arrow.contentMode = .center
        pan.delegate = self
        pan.maximumNumberOfTouches = 1
        doubleTap.numberOfTapsRequired = 2
        doubleTap.cancelsTouchesInView = false
        doubleTap.delegate = self
        scroll.addGestureRecognizer(pan)
        scroll.addGestureRecognizer(doubleTap)
        scroll.panGestureRecognizer.require(toFail: pan)
    }

    /// Which way a message is pulled: to the left where a page goes back to the right.
    private var way: CGFloat {
        page.effectiveUserInterfaceLayoutDirection == .rightToLeft ? 1 : -1
    }

    private func bubble(at gesture: UIGestureRecognizer) -> BoardBubbleView? {
        let place = gesture.location(in: pile)
        return pile.subviews.lazy.compactMap { $0 as? BoardBubbleView }.first { $0.frame.contains(place) }
    }

    @objc private func panned(_ pan: UIPanGestureRecognizer) {
        switch pan.state {
        case .began:
            pulled = bubble(at: pan)
            isFar = false
            if let pulled {
                pulled.superview?.addSubview(arrow)
                arrow.sizeToFit()
            }
            follow(pan)
        case .changed:
            follow(pan)
        case .ended:
            let answered = isFar ? pulled : nil
            letGo()
            answered.map(onReply)
        default:
            letGo()
        }
    }

    private func follow(_ pan: UIPanGestureRecognizer) {
        guard let pulled else {
            return
        }
        let wanted = max(0, pan.translation(in: page).x * way)
        let distance = wanted < Self.threshold ? wanted : min(Self.reach, Self.threshold + (wanted - Self.threshold) * 0.35)
        pulled.pull(by: distance * way)
        let progress = min(1, distance / Self.threshold)
        let edge = way < 0 ? pulled.frame.maxX - 14 : pulled.frame.minX + 14
        arrow.center = CGPoint(x: edge, y: pulled.frame.midY)
        arrow.alpha = progress
        let size = BoardMotion.isReduced ? 1 : 0.5 + progress * (isFar ? 0.65 : 0.5)
        arrow.transform = CGAffineTransform(scaleX: way < 0 ? size : -size, y: size)
        let isFarNow = distance >= Self.threshold
        if isFarNow != isFar {
            isFar = isFarNow
            if isFar {
                MidgarHaptics.shared.play(.impact(.light))
            }
        }
    }

    private func letGo() {
        guard let pulled else {
            return
        }
        self.pulled = nil
        UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0, options: [.allowUserInteraction]) { [arrow] in
            pulled.pull(by: 0)
            arrow.alpha = 0
        } completion: { [weak self] _ in
            if self?.pulled == nil {
                self?.arrow.removeFromSuperview()
            }
        }
    }

    @objc private func tappedTwice(_ tap: UITapGestureRecognizer) {
        bubble(at: tap).map(onHeart)
    }
}

extension BoardGestures: UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard recognizer === pan else {
            return bubble(at: recognizer)?.takesReactions == true
        }
        let speed = pan.velocity(in: page)
        return speed.x * way > abs(speed.y) * 1.3 && bubble(at: pan)?.takesReply == true
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        recognizer === doubleTap
    }
}
#endif
