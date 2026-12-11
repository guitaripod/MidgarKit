#if os(iOS)
import Testing
import UIKit
@testable import MidgarUI

/// The press hints: a held view sinks and springs back to identity, a pressable view gains one tracker however often
/// it is asked, the tracker never takes the touch from the view's own tap, and the pointer lifts both.
@Suite @MainActor struct MidgarPressTests {
    @Test func aHeldViewSinksAndSpringsBack() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        view.midgarShowsPress(true)
        #expect(view.transform == CGAffineTransform(scaleX: MidgarPress.pressedScale, y: MidgarPress.pressedScale))
        view.midgarShowsPress(false)
        #expect(view.transform == .identity)
    }

    @Test func aPressableViewGainsOneTrackerThatLeavesTheTouchAlone() throws {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let tap = UITapGestureRecognizer()
        view.addGestureRecognizer(tap)
        view.midgarPressable(cornerRadius: 16)
        view.midgarPressable(cornerRadius: 16)

        let trackers = (view.gestureRecognizers ?? []).compactMap { $0 as? MidgarPressTracker }
        #expect(trackers.count == 1)
        let tracker = try #require(trackers.first)
        #expect(!tracker.cancelsTouchesInView)
        #expect(!tracker.delaysTouchesBegan)
        #expect(!tracker.canPrevent(tap))
        #expect(view.hoverStyle != nil)
    }

    @Test func aResetTrackerReleasesItsView() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        view.midgarPressable()
        view.midgarShowsPress(true)
        let tracker = view.gestureRecognizers?.first { $0 is MidgarPressTracker }
        tracker?.reset()
        #expect(view.transform == .identity)
    }
}
#endif
