#if os(iOS)
import Testing
import UIKit
@testable import MidgarOffersUI

@Suite(.serialized) @MainActor struct RibbonRoomTests {
    @MainActor private struct Page {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 700))
        let scroller = UIScrollView()
        let place = UIView()

        /// A screen of rows whose ribbon stands 8 points under the top and is 66 points tall.
        init(contentHeight: CGFloat = 2_000) {
            let host = UIViewController()
            window.rootViewController = host
            window.isHidden = false
            scroller.contentInsetAdjustmentBehavior = .never
            scroller.contentInset.top = 100
            scroller.contentSize = CGSize(width: 393, height: contentHeight)
            scroller.frame = host.view.bounds
            host.view.addSubview(scroller)
            place.frame = CGRect(x: 0, y: 108, width: 393, height: 66)
            host.view.addSubview(place)
            scroller.contentOffset.y = -100
        }

        /// Where the first row stands in the window.
        var firstRow: CGFloat { scroller.convert(CGPoint.zero, to: nil).y }
    }

    @Test func aRestingScreenSlidesDownAndBack() throws {
        let page = Page()
        let room = try #require(MidgarOfferRibbonRoom(in: page.scroller, for: page.place))
        room.open()
        #expect(page.firstRow == page.place.frame.maxY + 8 && page.scroller.contentInset.top == 182)
        #expect(room.drift(of: page.place) == 0)
        room.close()
        #expect(page.firstRow == 100 && page.scroller.contentInset.top == 100)
    }

    @Test func aScrolledScreenKeepsItsPlace() {
        let page = Page()
        page.scroller.contentOffset.y = 300
        #expect(MidgarOfferRibbonRoom(in: page.scroller, for: page.place) == nil)
    }

    @Test func contentThatStartsLowerNeedsNoRoom() {
        let page = Page()
        page.place.frame.origin.y = 10
        #expect(MidgarOfferRibbonRoom(in: page.scroller, for: page.place) == nil)
    }

    @Test func theRibbonScrollsWithTheContentAndTheRoomGoesUnseen() throws {
        let page = Page()
        let room = try #require(MidgarOfferRibbonRoom(in: page.scroller, for: page.place))
        room.open()
        page.scroller.contentOffset.y += 30
        #expect(room.drift(of: page.place) == -30)
        page.scroller.contentOffset.y = 40
        room.close()
        #expect(page.scroller.contentOffset.y == 40 && page.scroller.contentInset.top == 100)
    }

    @Test func aTallerRibbonGetsMoreRoom() throws {
        let page = Page()
        let room = try #require(MidgarOfferRibbonRoom(in: page.scroller, for: page.place))
        room.open()
        page.place.frame.size.height = 120
        room.fit(page.place)
        #expect(page.firstRow == page.place.frame.maxY + 8 && page.scroller.contentInset.top == 236)
        room.close()
        #expect(page.scroller.contentInset.top == 100)
    }

    /// An app that sets its insets while the ribbon is out has taken the room itself, and it is not taken twice.
    @Test func insetsTheAppSetAreLeftAlone() throws {
        let page = Page()
        let room = try #require(MidgarOfferRibbonRoom(in: page.scroller, for: page.place))
        room.open()
        page.scroller.contentInset.top = 90
        #expect(room.drift(of: page.place) == 0)
        room.close()
        #expect(page.scroller.contentInset.top == 90)
    }

    @Test func aShortPageStillGetsItsRoomBack() throws {
        let page = Page(contentHeight: 200)
        let room = try #require(MidgarOfferRibbonRoom(in: page.scroller, for: page.place))
        room.open()
        #expect(page.firstRow == page.place.frame.maxY + 8)
        room.close()
        #expect(page.firstRow == 100)
    }
}
#endif
