#if os(iOS) && DEBUG
import Testing
import UIKit
@testable import MidgarUI

/// The sidebar standing in a split view's column: the same lists as the phone's panel, with a mark on the place the
/// person is, a tap heard at once and the mark kept on the place the app ended up at, and a head whose picture stays
/// through every reload.
@Suite(.serialized) @MainActor struct MidgarSidebarColumnTests {
    @MainActor final class Places: NSObject, MidgarSidebarDelegate {
        var content = MidgarSidebarGallery.content
        var standing: String? = "home"
        var picked: [String] = []
        var opened = 0

        func sidebarContent(_ sidebar: MidgarSidebar) -> MidgarSidebarContent { content }
        func sidebarStandingItem(_ sidebar: MidgarSidebar) -> String? { standing }
        func sidebarFront(_ sidebar: MidgarSidebar) -> UIViewController? { nil }
        func sidebar(_ sidebar: MidgarSidebar, didSelect item: MidgarSidebarItem) { picked.append("open " + item.id) }
        func sidebar(_ sidebar: MidgarSidebar, didSelectLocked item: MidgarSidebarItem) { picked.append("locked " + item.id) }
        func sidebarDidSelectHeader(_ sidebar: MidgarSidebar) { picked.append("header") }
        func sidebarDidSelectFooter(_ sidebar: MidgarSidebar) { picked.append("footer") }
        func sidebarDidOpen(_ sidebar: MidgarSidebar) { opened += 1 }
        func sidebar(_ sidebar: MidgarSidebar, imageFor art: MidgarSidebarArt) async -> UIImage? {
            UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
                UIColor.orange.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
            }
        }
    }

    private func withColumn<T>(_ places: Places, _ body: @MainActor (MidgarSidebar, MidgarSidebarColumn, MidgarSidebarPanel) async throws -> T) async throws -> T {
        let host = UIViewController()
        let sidebar = MidgarSidebar(host: host)
        sidebar.delegate = places
        let column = MidgarSidebarColumn(of: sidebar)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 834))
        window.rootViewController = column
        window.isHidden = false
        defer { window.isHidden = true }
        column.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(400))
        let panel = try #require(column.view.subviews.compactMap { $0 as? MidgarSidebarPanel }.first)
        return try await body(sidebar, column, panel)
    }

    private func marked(_ panel: MidgarSidebarPanel) throws -> [IndexPath] {
        let list = try #require(Self.views(MidgarSidebarList.self, in: panel).first)
        return list.indexPathsForSelectedItems ?? []
    }

    @Test func theColumnListsWhatTheAppHasAndMarksWhereThePersonIs() async throws {
        let places = Places()
        try await withColumn(places) { sidebar, column, panel in
            #expect(sidebar.column === column)
            #expect(panel.content == places.content)
            #expect(panel.isShowing)
            #expect(places.opened == 1)
            #expect(MidgarSidebar.spokenElements(in: panel).contains("Home, selected"))
            #expect(try marked(panel).count == 1)

            let home = try marked(panel)
            places.standing = "downloads"
            column.stand()
            #expect(try marked(panel).count == 1)
            #expect(try marked(panel) != home)
        }
    }

    /// The app hears a tap at once, a locked item goes to the purchase, and the mark stays where the app says it stands.
    @Test func aTapIsHeardAtOnceAndTheMarkStaysWhereTheAppIs() async throws {
        let places = Places()
        try await withColumn(places) { _, _, panel in
            let home = try marked(panel)
            panel.follow(try #require(panel.content.item("search")))
            let locked = try #require(panel.content.allItems.first { $0.access.isLocked })
            panel.follow(locked)
            #expect(places.picked == ["open search", "locked \(locked.id)"])
            #expect(try marked(panel) == home)
        }
    }

    /// A reload that changes only the words leaves the round picture standing: the initials never flash in between.
    @Test func theHeadKeepsItsPictureThroughAReload() async throws {
        let places = Places()
        places.content.header = MidgarSidebarHeader(name: "Marcus", subtitle: "Level 1", avatar: MidgarSidebarArt("me", shape: .circle))
        try await withColumn(places) { sidebar, _, panel in
            let avatar = try #require(Self.views(MidgarSidebarAvatar.self, in: panel).first)
            #expect(avatar.showsPicture)
            places.content.header?.subtitle = "Level 2"
            sidebar.reload()
            #expect(avatar.showsPicture)
            places.content.header?.avatar = MidgarSidebarArt("another", shape: .circle)
            sidebar.reload()
            #expect(!avatar.showsPicture, "a picture of somebody else never stands in for the new one")
        }
    }

    /// A caption's longest word stands whole on its line at the shelf's own width.
    @Test func aShelfNeverBreaksAWordInTwo() async throws {
        let places = Places()
        let names = ["Buddhism", "Zoroastrianism", "Egyptian Afterlife", "Greek Underworld"]
        places.content = MidgarSidebarContent(sections: [MidgarSidebarSection(id: "paths", items: [
            .shelf("paths", title: "Paths", items: names.map {
                .row("path.\($0)", title: $0, symbol: "moon.stars.fill", art: MidgarSidebarArt($0, shape: .poster))
            }),
        ])])
        try await withColumn(places) { _, _, panel in
            let tiles = Self.views(MidgarSidebarShelfTile.self, in: panel)
            #expect(tiles.count == names.count)
            let full = MidgarSidebarStyle.shelfCaption.pointSize
            for tile in tiles {
                let caption = try #require(Self.views(UILabel.self, in: tile).first { names.contains($0.text ?? "") })
                #expect(caption.font.pointSize >= full * 0.75 - 0.01)
                guard caption.font.pointSize > full * 0.75 + 0.01 else { continue }
                for word in (caption.text ?? "").split(separator: " ") {
                    let width = (String(word) as NSString).size(withAttributes: [.font: caption.font as Any]).width
                    #expect(width <= caption.bounds.width, "\(word) is \(width) wide in \(caption.bounds.width)")
                }
            }
        }
    }

    /// Every view of `type` under `root` that is on screen.
    private static func views<V: UIView>(_ type: V.Type, in root: UIView) -> [V] {
        guard !root.isHidden else { return [] }
        return ((root as? V).map { [$0] } ?? []) + root.subviews.flatMap { views(type, in: $0) }
    }
}
#endif
