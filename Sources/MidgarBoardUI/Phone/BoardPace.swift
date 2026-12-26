#if os(iOS) || os(visionOS)
import MidgarCore
import UIKit

/// Lets a page grow a little in every frame instead of a lot in one, so that a scroll keeps its pace. It waits while the page scrolls by itself, since such a scroll knows only the place it goes to and a page that grew would have moved it, and while the page is beyond one of its ends and on its way back.
@MainActor
final class BoardPace {
    /// How many frames a page rests before it counts as still. A scroll that has only begun does not move at first.
    static let rest = 3

    private weak var scroll: UIScrollView?
    private let grow: () -> Bool
    private var link: CADisplayLink?
    private var last: CGFloat?
    private var stillFrames = 0

    /// - Parameter grow: makes the page grow a little, and tells whether there is more to do.
    init(_ scroll: UIScrollView, grow: @escaping () -> Bool) {
        self.scroll = scroll
        self.grow = grow
    }

    var isRunning: Bool {
        link != nil
    }

    func run() {
        guard link == nil else {
            return
        }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = MidgarFrameRate.follow.range()
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
        last = nil
        stillFrames = 0
    }

    @objc func tick() {
        guard let scroll else {
            stop()
            return
        }
        guard mayGrow(scroll) else {
            return
        }
        guard grow() else {
            stop()
            return
        }
        last = scroll.contentOffset.y
    }

    private func mayGrow(_ scroll: UIScrollView) -> Bool {
        let place = scroll.contentOffset.y
        stillFrames = place == last ? stillFrames + 1 : 0
        last = place
        let top = -scroll.adjustedContentInset.top
        let end = max(top, scroll.contentSize.height + scroll.adjustedContentInset.bottom - scroll.bounds.height)
        guard place > top - 1, place < end + 1 else {
            return false
        }
        return scroll.isDragging || scroll.isDecelerating || stillFrames >= Self.rest
    }
}
#endif
