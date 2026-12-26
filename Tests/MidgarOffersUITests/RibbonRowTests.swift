#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import MidgarOffersUI

/// A SwiftUI screen keeps the ribbon's room itself, as an empty row at the head of its content.
@Suite(.serialized) @MainActor struct RibbonRowTests {
    @MainActor private final class Row: ObservableObject {
        @Published var height: CGFloat = 0
    }

    private struct Screen: View {
        @ObservedObject var row: Row

        var body: some View {
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: row.height)
                    ForEach(0 ..< 40, id: \.self) { Text("Row \($0)").frame(maxWidth: .infinity, minHeight: 60) }
                }
            }
        }
    }

    @MainActor private struct Page {
        let row = Row()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 700))
        let place = UIView()
        let scroller: UIScrollView

        init() async throws {
            let host = UIHostingController(rootView: Screen(row: row))
            window.rootViewController = host
            window.isHidden = false
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(100))
            scroller = try #require(Self.scrollView(in: host.view))
            place.frame = CGRect(x: 0, y: scroller.convert(CGPoint.zero, to: host.view).y + 8, width: 393, height: 66)
            host.view.addSubview(place)
        }

        func make() throws -> MidgarOfferRibbonRow {
            let made = MidgarOfferRibbonRow(in: scroller, for: place) { [row] height, _ in row.height = height }
            return try #require(made)
        }

        func settle() async throws {
            try await Task.sleep(for: .milliseconds(250))
            window.layoutIfNeeded()
        }

        private static func scrollView(in view: UIView) -> UIScrollView? {
            view as? UIScrollView ?? view.subviews.lazy.compactMap(scrollView).first
        }
    }

    @Test func theContentKeepsAnEmptyRowForTheRibbon() async throws {
        let page = try await Page()
        let tall = page.scroller.contentSize.height
        let row = try page.make()
        row.open()
        try await page.settle()
        #expect(page.row.height == 82)
        #expect(abs(page.scroller.contentSize.height - tall - 82) < 1)
        #expect(row.drift(of: page.place) == 0)
        row.close()
        #expect(page.row.height == 0)
    }

    @Test func theRibbonScrollsWithTheContent() async throws {
        let page = try await Page()
        let row = try page.make()
        row.open()
        try await page.settle()
        page.scroller.contentOffset.y += 30
        #expect(row.drift(of: page.place) == -30)
    }

    @Test func aReaderPastTheRowSeesNothingMove() async throws {
        let page = try await Page()
        let row = try page.make()
        row.open()
        try await page.settle()
        let rest = MidgarOfferRibbonRoom.rest(of: page.scroller)
        page.scroller.contentOffset.y = rest + 400
        row.close()
        try await page.settle()
        #expect(page.row.height == 0)
        #expect(abs(page.scroller.contentOffset.y - (rest + 400 - 82)) < 1)
    }

    @Test func aScrolledScreenKeepsItsPlace() async throws {
        let page = try await Page()
        page.scroller.contentOffset.y += 300
        let made = MidgarOfferRibbonRow(in: page.scroller, for: page.place) { _, _ in }
        #expect(made == nil)
    }
}
#endif
