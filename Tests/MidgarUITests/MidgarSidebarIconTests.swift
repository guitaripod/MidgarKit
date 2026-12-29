#if os(iOS) && DEBUG
import Testing
import UIKit
@testable import MidgarUI

/// The app's icon as a solid thing at the sidebar's head: found only in a bundle that carries both of its pictures, in the
/// avatar's place unless the app has a picture of its own, turning once for a panel that has come to rest, spinning with a
/// finger, and holding neither a display link nor its sheet once the panel is shut.
@Suite(.serialized) @MainActor struct MidgarSidebarIconTests {
    private static let steps = Double(MidgarSidebarIconTurn.steps)

    /// A bundle with the icon's pictures, or only those `files` names, drawn small.
    private static func bundle(_ files: [String] = [MidgarSidebarIcon.stillName, MidgarSidebarIcon.sheetName]) throws -> Bundle {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("icon-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        for file in files {
            let size = file == MidgarSidebarIcon.stillName ? CGSize(width: 24, height: 24) : CGSize(width: 24 * MidgarSidebarIconTurn.across, height: 24 * MidgarSidebarIconTurn.down)
            let picture = UIGraphicsImageRenderer(size: size, format: format).pngData { context in
                UIColor.orange.setFill()
                context.fill(CGRect(origin: .zero, size: size))
            }
            try picture.write(to: home.appendingPathComponent("\(file).\(MidgarSidebarIcon.fileType)"))
        }
        return try #require(Bundle(url: home))
    }

    /// The panel in a window with the icon of `bundle` as the app's, showing `header`.
    private func withPanel<T>(
        _ header: MidgarSidebarHeader = MidgarSidebarHeader(name: "Flaccy", subtitle: "Pro"), size: UIContentSizeCategory = .large,
        _ body: @MainActor (MidgarSidebarPanel, MidgarSidebarHeaderButton) async throws -> T
    ) async throws -> T {
        MidgarSidebarIcon.app = MidgarSidebarIcon(bundle: try Self.bundle())
        MidgarSidebarIconView.movesOverride = true
        MidgarSidebarIconView.lastWelcome = nil
        defer {
            MidgarSidebarIcon.app = nil
            MidgarSidebarIconView.movesOverride = nil
            MidgarSidebarIconView.lastWelcome = nil
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 700))
        let screen = UIViewController()
        window.rootViewController = screen
        window.isHidden = false
        defer { window.isHidden = true }
        let panel = MidgarSidebarPanel(memory: MidgarSidebarMemory(configuration: MidgarSidebarConfiguration()), purchaseName: nil)
        panel.traitOverrides.preferredContentSizeCategory = size
        panel.frame = window.bounds
        screen.view.addSubview(panel)
        var content = MidgarSidebarContent()
        content.header = header
        panel.show(content, standingOn: nil)
        panel.isShowing = true
        panel.layoutIfNeeded()
        return try await body(panel, try #require(Self.head(in: panel)))
    }

    private static func head(in view: UIView) -> MidgarSidebarHeaderButton? {
        view as? MidgarSidebarHeaderButton ?? view.subviews.lazy.compactMap(head).first
    }

    /// Waits until `isSo`, for as long as four seconds.
    private func wait(until isSo: () -> Bool) async throws -> Bool {
        for _ in 0..<200 where !isSo() { try await Task.sleep(for: .milliseconds(20)) }
        return isSo()
    }

    @Test func anAppHasItOnlyWithBothPictures() throws {
        #expect(MidgarSidebarIcon(bundle: try Self.bundle()) != nil)
        #expect(MidgarSidebarIcon(bundle: try Self.bundle([MidgarSidebarIcon.stillName])) == nil)
        #expect(MidgarSidebarIcon(bundle: try Self.bundle([MidgarSidebarIcon.sheetName])) == nil)
    }

    @Test func everyStepHasItsOwnPlaceOnTheSheet() {
        let places = (0..<MidgarSidebarIconTurn.steps).map { MidgarSidebarIconTurn.place(at: Double($0)) }
        #expect(Set(places.map { "\($0.origin)" }).count == MidgarSidebarIconTurn.steps)
        #expect(places.allSatisfy { CGRect(x: 0, y: 0, width: 1.0001, height: 1.0001).contains($0) })
        #expect(places[0].origin == .zero)
        #expect(places[MidgarSidebarIconTurn.across].minX == 0)
        #expect(MidgarSidebarIconTurn.place(at: -1) == places.last)
        #expect(MidgarSidebarIconTurn.place(at: Self.steps * 3 + 5.4) == places[5])
    }

    @Test(arguments: [(0.0, 0.0), (35, 0), (37, 72), (-37, -72), (150, 144)])
    func theIconSettlesOnTheNearestFace(_ angle: Double, _ facing: Double) {
        #expect(MidgarSidebarIconTurn.facing(angle) == facing)
    }

    @Test func itStandsInTheAvatarsPlaceUnlessThereIsAPicture() async throws {
        let plain = try await withPanel { _, head in head.icon?.bounds.width }
        #expect(plain == MidgarSidebarStyle.iconSide)
        let pictured = try await withPanel(MidgarSidebarHeader(name: "Flaccy", subtitle: "Pro", avatar: MidgarSidebarArt("me"))) { _, head in head.icon == nil }
        #expect(pictured)
    }

    @Test func aPictureThatComesLaterTakesItsPlace() async throws {
        let (before, after, again) = try await withPanel { panel, head in
            let before = head.icon != nil
            var content = panel.content
            content.header = MidgarSidebarHeader(name: "Marcus", subtitle: "Pro", avatar: MidgarSidebarArt("me"))
            panel.show(content, standingOn: nil)
            let after = head.icon != nil
            content.header = MidgarSidebarHeader(name: "Flaccy", subtitle: "Pro")
            panel.show(content, standingOn: nil)
            return (before, after, head.icon?.panelShows)
        }
        #expect(before && !after)
        #expect(again == true, "an icon put back on an open panel knows the panel is open")
    }

    @Test func itGrowsWithTheTextOnlyAsFarAsItStaysSharp() async throws {
        let side = try await withPanel(size: .accessibilityExtraExtraExtraLarge) { _, head in head.icon?.bounds.width }
        #expect(side == MidgarSidebarStyle.iconLargestSide)
    }

    @Test func itTurnsOnceForAPanelAtRestAndThenHoldsStill() async throws {
        try await withPanel { panel, head in
            let icon = try #require(head.icon)
            #expect(!icon.isUnrolled, "nothing is in memory before the first turn")
            panel.cameToRest()
            #expect(try await wait { icon.isTurning })
            var angles: [Double] = []
            while icon.isTurning {
                angles.append(icon.angle)
                try await Task.sleep(for: .milliseconds(20))
            }
            #expect(angles == angles.sorted() && (angles.max() ?? 0) > Self.steps / 2, "\(angles)")
            #expect(icon.angle == 0)
            panel.cameToRest()
            try await Task.sleep(for: .milliseconds(200))
            #expect(!icon.isTurning, "a panel opened again within the minute stays calm")
        }
    }

    @Test func itStaysStillWithReduceMotionButFollowsAFinger() async throws {
        try await withPanel { panel, head in
            MidgarSidebarIconView.movesOverride = false
            let icon = try #require(head.icon)
            panel.cameToRest()
            try await Task.sleep(for: .milliseconds(200))
            #expect(!icon.isTurning && !icon.isUnrolled)
            icon.take()
            icon.drag(by: icon.bounds.width / 4)
            #expect(icon.angle == Self.steps / 4)
            icon.letGo(at: 4_000)
            icon.step(to: MidgarSidebarStyle.iconSettle * 0.5)
            #expect((0..<Self.steps / 4).contains(icon.angle), "it goes back to its face and is not thrown")
        }
    }

    @Test func aFingerSpinsItAndAThrowCarriesItOn() async throws {
        try await withPanel { _, head in
            let icon = try #require(head.icon)
            icon.take()
            icon.drag(by: icon.bounds.width)
            #expect(icon.angle == Self.steps)
            icon.letGo(at: 1_000)
            icon.step(to: MidgarSidebarStyle.iconSettle * 0.95)
            #expect(icon.angle > Self.steps * 4)
            icon.step(to: MidgarSidebarStyle.iconSettle)
            #expect(!icon.isTurning && icon.angle == 0)
        }
    }

    @Test func aFingerCatchesATurnUnderWay() async throws {
        try await withPanel { panel, head in
            let icon = try #require(head.icon)
            panel.cameToRest()
            #expect(try await wait { icon.angle > 5 })
            icon.take()
            let caught = icon.angle
            try await Task.sleep(for: .milliseconds(100))
            #expect(icon.angle == caught && !icon.isTurning)
        }
    }

    @Test func aShutPanelStopsItAndLetsGoOfItsSheet() async throws {
        try await withPanel { panel, head in
            let icon = try #require(head.icon)
            panel.cameToRest()
            #expect(try await wait { icon.isTurning })
            #expect(icon.isUnrolled)
            panel.isShowing = false
            #expect(!icon.isTurning && !icon.isUnrolled && icon.angle == 0)
        }
    }

    @Test func onlyAFingerOnTheIconSpinsIt() async throws {
        try await withPanel { panel, head in
            let icon = try #require(head.icon)
            let middle = icon.convert(CGPoint(x: icon.bounds.midX, y: icon.bounds.midY), to: head)
            #expect(head.isOnIcon(middle))
            #expect(!head.isOnIcon(CGPoint(x: middle.x + icon.bounds.width, y: middle.y)))
            #expect(head.gestureRecognizers?.count == 1)
            #expect(head.meet(middle))
            head.isHighlighted = true
            #expect(head.alpha == 1 && icon.isPressed, "the icon gives under a finger and the head does not blink")
            head.isHighlighted = false
            #expect(!icon.isPressed)
            #expect(!head.meet(CGPoint(x: head.bounds.midX + 40, y: middle.y)))
            head.isHighlighted = true
            #expect(head.alpha < 1 && !icon.isPressed)
            head.isHighlighted = false
            #expect(panel.firstElement === head && head.isAccessibilityElement)
        }
    }
}
#endif
