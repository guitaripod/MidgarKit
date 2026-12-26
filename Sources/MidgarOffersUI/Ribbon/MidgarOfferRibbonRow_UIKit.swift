#if canImport(UIKit) && (os(iOS) || os(visionOS))
import UIKit

/// Makes room on a screen that lays itself out, such as a SwiftUI one, whose scroll view would take a borrowed inset straight back. The screen is told how tall an empty row to keep at the head of its content, and zero once it may go.
@MainActor
final class MidgarOfferRibbonRow: MidgarOfferRibbonMakingRoom {
    private static let look: Duration = .milliseconds(100)
    private static let patience: Duration = .seconds(1)

    private let scroller: UIScrollView
    private let give: @MainActor (CGFloat, Bool) -> Void
    /// Where the content started when the ribbon landed, in the ribbon's own surroundings.
    private let start: CGFloat
    private var height: CGFloat
    private var isOpen = false
    private var closing: Task<Void, Never>?
    private var shrinking: NSKeyValueObservation?

    /// - Parameters:
    ///   - scroller: What scrolls on the screen.
    ///   - place: Where the ribbon stands, laid out in its final size.
    ///   - give: Sets the height of the empty row, and says whether the change is seen and slides.
    /// - Returns: Nothing when the content is scrolled, or starts under the ribbon anyway.
    init?(in scroller: UIScrollView, for place: UIView, give: @escaping @MainActor (CGFloat, Bool) -> Void) {
        guard let parent = place.superview, MidgarOfferRibbonRoom.isAtRest(scroller) else {
            return nil
        }
        let start = scroller.convert(CGPoint.zero, to: parent).y
        let end = place.center.y + place.bounds.height / 2 + MidgarOfferRibbonRoom.gap
        guard end > start else {
            return nil
        }
        self.scroller = scroller
        self.give = give
        self.start = start
        height = end - start
    }

    func open() {
        isOpen = true
        give(height, true)
    }

    func fit(_ place: UIView) {
        let wanted = place.center.y + place.bounds.height / 2 + MidgarOfferRibbonRoom.gap - start
        guard isOpen, closing == nil, place.bounds.height > 0, abs(wanted - height) > 0.5 else {
            return
        }
        height = wanted
        give(wanted, true)
    }

    func drift(of place: UIView) -> CGFloat {
        guard isOpen, let parent = place.superview else {
            return 0
        }
        return scroller.convert(.zero, to: parent).y - start
    }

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

    /// Answers whether the row is gone.
    private func takeBack() -> Bool {
        guard !scroller.isTracking, !scroller.isDecelerating, scroller.refreshControl?.isRefreshing != true else {
            return false
        }
        isOpen = false
        let isPassed = scroller.contentOffset.y >= MidgarOfferRibbonRoom.rest(of: scroller) + height
        if isPassed {
            holdStillWhileItShrinks()
        }
        give(0, !isPassed)
        return true
    }

    /// The reader has passed the row: when the content loses its height, it moves up by as much in the same frame, so nothing on screen does.
    private func holdStillWhileItShrinks() {
        let tall = scroller.contentSize.height
        shrinking = scroller.observe(\.contentSize, options: [.new]) { [self] scroller, change in
            MainActor.assumeIsolated {
                guard let now = change.newValue?.height, now < tall - 0.5 else {
                    return
                }
                shrinking = nil
                scroller.contentOffset.y -= tall - now
            }
        }
        Task {
            try? await Task.sleep(for: Self.patience)
            shrinking = nil
        }
    }
}
#endif
