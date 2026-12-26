#if canImport(UIKit) && (os(iOS) || os(visionOS))
import UIKit

/// The room a screen makes for the ribbon while it is out.
@MainActor
protocol MidgarOfferRibbonMakingRoom: AnyObject {
    /// Slides the content down, with the ribbon's landing.
    func open()
    /// Follows the ribbon to another height, when the window turns or the words grow.
    func fit(_ place: UIView)
    /// How far the ribbon has to move from where it is laid out to stay at the head of the content, as a row of it would.
    func drift(of place: UIView) -> CGFloat
    /// Takes the room back once that moves nothing under a finger.
    func close()
}

/// Makes room on a UIKit screen, whose scroll view's inset it borrows. What the screen shows slides down as the ribbon lands, so no button and no word of the app's own lies under it, and slides back once the ribbon is gone.
///
/// Only a screen that rests at the top of its content makes room. Further down nothing moves under the reader, and the ribbon lies over the content.
@MainActor
final class MidgarOfferRibbonRoom: MidgarOfferRibbonMakingRoom {
    private static let slide: TimeInterval = 0.34
    private static let dissolve: TimeInterval = 0.24
    private static let look: Duration = .milliseconds(100)
    /// Kept free under the ribbon, for a screen whose content starts right at its top.
    static let gap: CGFloat = 8

    private let scroller: UIScrollView
    /// From where the content starts at rest to the top of the ribbon.
    private let lead: CGFloat
    private var height: CGFloat
    /// The scroll view's own top inset with the room in it. A smaller one means the app has set its insets anew, and the room went with them.
    private var given: CGFloat = 0
    private var isOpen = false
    private var closing: Task<Void, Never>?

    /// - Parameters:
    ///   - scroller: What scrolls on the screen.
    ///   - place: Where the ribbon stands, laid out in its final size.
    /// - Returns: Nothing when the content is scrolled, or starts under the ribbon anyway.
    init?(in scroller: UIScrollView, for place: UIView) {
        let start = scroller.convert(CGPoint.zero, to: nil).y
        let spot = place.convert(place.bounds, to: nil)
        guard Self.isAtRest(scroller), spot.maxY > start else {
            return nil
        }
        self.scroller = scroller
        lead = spot.minY - start
        height = spot.maxY + Self.gap - start
    }

    /// Slides the content down. Runs inside the ribbon's own landing, and dissolves instead where motion is reduced.
    func open() {
        guard !isOpen else {
            return
        }
        isOpen = true
        guard UIAccessibility.isReduceMotionEnabled else {
            return give()
        }
        UIView.transition(with: scroller, duration: Self.dissolve, options: [.transitionCrossDissolve, .allowUserInteraction]) { self.give() }
    }

    private func give() {
        scroller.contentInset.top += height
        given = scroller.contentInset.top
        scroller.contentOffset.y = Self.rest(of: scroller)
        scroller.layoutIfNeeded()
    }

    func fit(_ place: UIView) {
        let wanted = lead + place.bounds.height + Self.gap
        guard isOpen, closing == nil, place.bounds.height > 0, abs(wanted - height) > 0.5, scroller.contentInset.top >= given else {
            return
        }
        let isAtRest = Self.isAtRest(scroller)
        scroller.contentInset.top += wanted - height
        given = scroller.contentInset.top
        height = wanted
        if isAtRest {
            scroller.contentOffset.y = Self.rest(of: scroller)
        }
    }

    func drift(of place: UIView) -> CGFloat {
        guard isOpen, scroller.contentInset.top >= given, let parent = place.superview else {
            return 0
        }
        return scroller.convert(.zero, to: parent).y - (place.center.y + place.bounds.height / 2 + Self.gap)
    }

    /// Takes the room back once that moves nothing under a finger: at once when the content has already passed it, otherwise as soon as the screen rests.
    func close() {
        guard isOpen, closing == nil else {
            return
        }
        if !takeBack() {
            closing = Task { [self] in
                repeat {
                    try? await Task.sleep(for: Self.look)
                } while !takeBack()
            }
        }
    }

    /// Answers whether the room is gone.
    private func takeBack() -> Bool {
        guard scroller.refreshControl?.isRefreshing != true else {
            return false
        }
        guard scroller.contentInset.top >= given else {
            isOpen = false
            return true
        }
        let offset = scroller.contentOffset
        if offset.y >= Self.rest(of: scroller) + height {
            isOpen = false
            scroller.contentInset.top -= height
            if scroller.contentOffset != offset {
                scroller.contentOffset = offset
            }
            return true
        }
        guard !scroller.isTracking, !scroller.isDecelerating else {
            return false
        }
        isOpen = false
        slideBack()
        return true
    }

    private func slideBack() {
        let back = { [self] in
            scroller.contentInset.top -= height
            scroller.contentOffset.y = Self.rest(of: scroller)
            scroller.layoutIfNeeded()
        }
        guard scroller.window != nil else {
            return back()
        }
        if UIAccessibility.isReduceMotionEnabled {
            UIView.transition(with: scroller, duration: Self.dissolve, options: [.transitionCrossDissolve, .allowUserInteraction], animations: back)
        } else {
            UIView.animate(withDuration: Self.slide, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState], animations: back)
        }
    }

    static func rest(of scroller: UIScrollView) -> CGFloat {
        -scroller.adjustedContentInset.top
    }

    static func isAtRest(_ scroller: UIScrollView) -> Bool {
        abs(scroller.contentOffset.y - rest(of: scroller)) < 1
    }
}
#endif
