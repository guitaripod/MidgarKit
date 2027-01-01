#if os(iOS) && DEBUG
import MidgarStage
import Testing
import UIKit
@testable import MidgarUI

/// What the app has moving across the panel's very top: flush with its edges, behind a head that stands light on it,
/// pressed by nothing, folding into the bar as the list scrolls, and giving way to the tier on sale.
@Suite(.serialized) @MainActor struct MidgarSidebarCanopyTests {
    private static let size = CGSize(width: 393, height: 852)
    private static let art = MidgarSidebarArt("canopy")

    private static func content(premium: Bool = false) -> MidgarSidebarContent {
        var content = MidgarSidebarGallery.content
        if !premium {
            for index in content.sections.indices {
                content.sections[index].items.removeAll { if case .premium = $0.kind { true } else { false } }
            }
        }
        content.canopy = art
        return content
    }

    private struct Open {
        let window: UIWindow
        let panel: MidgarSidebarPanel
        let live: UIView
        let asked: () -> Int

        func find<V: UIView>(_ type: V.Type) -> V? { Self.find(type, in: panel) }

        private static func find<V: UIView>(_ type: V.Type, in root: UIView) -> V? {
            if let match = root as? V { return match }
            for view in root.subviews { if let found = find(type, in: view) { return found } }
            return nil
        }
    }

    private func open(_ content: MidgarSidebarContent, textSize: UIContentSizeCategory? = nil, in size: CGSize = size) throws -> Open {
        let suite = "midgar.sidebar.canopy.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let memory = MidgarSidebarMemory(configuration: MidgarSidebarConfiguration(), defaults: defaults)
        let overlay = MidgarSidebarOverlayView(frame: CGRect(origin: .zero, size: size), memory: memory, purchaseName: nil)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size)), host = UIViewController()
        window.rootViewController = host
        if let textSize { host.traitOverrides.preferredContentSizeCategory = textSize }
        window.isHidden = false
        let live = UIView()
        var asked = 0
        overlay.panel.liveViews = { art in
            guard art == Self.art else { return nil }
            asked += 1
            return live
        }
        host.view.addSubview(overlay)
        overlay.panel.show(content, standingOn: nil)
        overlay.place = 1
        window.layoutIfNeeded()
        overlay.setNeedsLayout()
        overlay.layoutIfNeeded()
        defaults.removePersistentDomain(forName: suite)
        return Open(window: window, panel: overlay.panel, live: live, asked: { asked })
    }

    @Test func liesFlushWithTheTopAndBothSidesBehindTheHead() throws {
        let open = try open(Self.content())
        defer { open.window.isHidden = true }
        let frame = open.live.convert(open.live.bounds, to: open.panel)
        let head = try #require(open.find(MidgarSidebarHeaderButton.self)), list = try #require(open.find(MidgarSidebarList.self))
        let headFrame = head.convert(head.bounds, to: open.panel)
        #expect(frame.minX == 0 && frame.width == open.panel.bounds.width && abs(frame.minY) < 0.5, "\(frame)")
        #expect(frame.maxY > headFrame.maxY + 60)
        #expect(abs(open.live.layoutMargins.top - headFrame.maxY) < 0.5 && open.live.layoutMargins.bottom == MidgarSidebarCanopyView.melt)
        #expect(head.overrideUserInterfaceStyle == .dark)
        let first = try #require(list.visibleCells.map { $0.convert($0.bounds, to: open.panel).minY }.min())
        #expect(first >= frame.maxY - 0.5, "the first row, at \(first), begins under it, which ends at \(frame.maxY)")
        open.panel.show(Self.content(), standingOn: nil)
        #expect(open.asked() == 1)
    }

    @Test func takesNoTouchAndSaysNothing() throws {
        let open = try open(Self.content())
        defer { open.window.isHidden = true }
        let canopy = try #require(open.find(MidgarSidebarCanopyView.self))
        let hit = open.panel.hitTest(CGPoint(x: open.panel.bounds.midX, y: open.live.layoutMargins.top + 40), with: nil)
        #expect(hit.map { !$0.isDescendant(of: canopy) } ?? true)
        #expect(canopy.accessibilityElementsHidden && !canopy.isUserInteractionEnabled)
    }

    @Test func foldsIntoTheBarBehindTheHeadAndNeverLeavesItBare() throws {
        let open = try open(Self.content())
        defer { open.window.isHidden = true }
        let list = try #require(open.find(MidgarSidebarList.self)), head = try #require(open.find(MidgarSidebarHeaderButton.self))
        let bar = head.convert(head.bounds, to: open.panel).maxY, size = open.live.bounds.size, margins = open.live.layoutMargins
        var last = open.live.convert(open.live.bounds, to: open.panel).maxY
        for step in 1...30 {
            list.contentOffset.y = -list.adjustedContentInset.top + CGFloat(step) * 12
            list.layoutIfNeeded()
            let foot = open.live.convert(open.live.bounds, to: open.panel).maxY
            #expect(foot <= last + 0.5 && foot >= bar + MidgarSidebarCanopyView.melt - 0.5, "\(step): \(foot)")
            #expect(open.live.bounds.size == size && open.live.layoutMargins == margins, "a scroll only moves it")
            last = foot
        }
        #expect(abs(last - bar - MidgarSidebarCanopyView.melt) < 0.5)
    }

    @Test func givesWayToTheTierOnSaleAndComesWhenItIsBought() throws {
        let open = try open(Self.content(premium: true))
        defer { open.window.isHidden = true }
        let list = try #require(open.find(MidgarSidebarList.self))
        #expect(open.asked() == 0 && open.live.superview == nil)
        #expect(list.contentInset.top == MidgarSidebarStyle.listTopInset)
        open.panel.show(Self.content(), standingOn: nil)
        open.panel.layoutIfNeeded()
        #expect(open.asked() == 1 && open.live.superview != nil)
        #expect(list.contentInset.top > 60 && abs(list.contentOffset.y + list.adjustedContentInset.top) < 1)
        open.panel.show(Self.content(premium: true), standingOn: nil)
        open.panel.layoutIfNeeded()
        #expect(open.live.superview == nil && list.contentInset.top == MidgarSidebarStyle.listTopInset)
    }

    @Test func aHeadThatRidesInTheListKeepsTheAppearanceOfTheGlass() throws {
        let open = try open(Self.content(), textSize: .accessibilityExtraExtraExtraLarge)
        defer { open.window.isHidden = true }
        let head = try #require(open.find(MidgarSidebarHeaderButton.self))
        #expect(open.panel.headRides && head.overrideUserInterfaceStyle == .unspecified)
    }

    @Test func leavesMostOfAPhoneOnItsSideToTheList() throws {
        let open = try open(Self.content(), in: CGSize(width: 852, height: 393))
        defer { open.window.isHidden = true }
        let list = try #require(open.find(MidgarSidebarList.self))
        #expect(open.live.bounds.height > 0 && list.contentInset.top < open.panel.bounds.height * 0.25)
    }
}
#endif
