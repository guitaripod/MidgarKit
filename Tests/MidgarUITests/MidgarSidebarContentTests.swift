import Foundation
import Testing
#if os(iOS)
import UIKit
#endif
@testable import MidgarUI

struct MidgarSidebarContentTests {
    private func content(badge: String? = nil, locked: Bool = false, progress: Double = 0.4, health: MidgarSidebarStatus.Health = .good, extra: Bool = false) -> MidgarSidebarContent {
        var places: [MidgarSidebarItem] = [
            MidgarSidebarItem(id: "resume", kind: .lead(MidgarSidebarLead(action: "Resume", title: "Severance", detail: "S2 · E4", progress: progress))),
            .row("home", title: "Home", symbol: "house"),
            .row("downloads", title: "Downloads", symbol: "arrow.down.circle", badge: badge),
        ]
        if extra { places.append(.row("live", title: "Live TV", symbol: "antenna.radiowaves.left.and.right")) }
        return MidgarSidebarContent(
            header: MidgarSidebarHeader(name: "Marcus", subtitle: "arch"),
            sections: [
                MidgarSidebarSection(id: "places", items: places),
                MidgarSidebarSection(id: "library", title: "Library", items: [
                    .row("library.1", title: "Films", symbol: "film", access: locked ? .locked(feature: "shortcuts") : .open),
                ]),
                MidgarSidebarSection(id: "server", title: "Server", items: [
                    MidgarSidebarItem(id: "server", kind: .status(MidgarSidebarStatus(symbol: "server.rack", health: health, title: "arch", status: "Ready"))),
                ]),
            ],
            footer: MidgarSidebarFooter(text: "Crucible 2.18.0")
        )
    }

    @Test func structureIsEachSectionsTitleThenItsItems() {
        #expect(content().structure == [["", "resume", "home", "downloads"], ["Library", "library.1"], ["Server", "server"]])
        #expect(content(badge: "3", locked: true, progress: 0.9, health: .trouble).structure == content().structure)
        #expect(content(extra: true).structure != content().structure)
    }

    @Test func redrawsWhatStayedButShowsSomethingElse() {
        let before = content()
        #expect(content().redrawn(since: before).isEmpty)
        #expect(content(badge: "2").redrawn(since: before) == ["downloads"])
        #expect(content(locked: true).redrawn(since: before) == ["library.1"])
        #expect(content(progress: 0.8).redrawn(since: before) == ["resume"])
        #expect(content(health: .trouble).redrawn(since: before) == ["server"])
        #expect(content(extra: true).redrawn(since: before).isEmpty)
    }

    @Test func findsItemsByID() {
        let content = content(locked: true)
        #expect(content.item("library.1")?.access == .locked(feature: "shortcuts"))
        #expect(content.item("library.1")?.access.isLocked == true)
        #expect(content.item("home")?.access.isLocked == false)
        #expect(content.item("nowhere") == nil)
        #expect(content.itemsByID.count == 5)
    }

    @Test func spokenLabelsDefaultToWhatTheCardSays() {
        #expect(MidgarSidebarLead(action: "Play", title: "Dune").spokenLabel == "Play Dune")
        #expect(MidgarSidebarStatus(symbol: "server.rack", title: "arch", status: "Ready", tallies: ["14 Recaps"]).spokenLabel == "arch, Ready, 14 Recaps")
        let offer = MidgarSidebarOffer(symbol: "sparkles", title: "Every library at a swipe", body: "With Pro.", action: "Try Free")
        #expect(offer.spokenLabel == "Try Free")
        #expect(offer.spokenValue == "Every library at a swipe. With Pro.")
        #expect(MidgarSidebarItem.row("home", title: "Home", symbol: "house").title == "Home")
    }

    @Test func remembersFoldsAndTheFirstLook() {
        let name = "midgar.sidebar.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defer { defaults.removePersistentDomain(forName: name) }
        let memory = MidgarSidebarMemory(configuration: MidgarSidebarConfiguration(foundKey: "found", foldsKey: "folds"), defaults: defaults)
        #expect(memory.owesFirstLook)
        memory.found()
        #expect(!memory.owesFirstLook)
        memory.set("library", folded: true)
        memory.set("you", folded: true)
        memory.set("library", folded: false)
        #expect(memory.folded == ["you"])
        #expect(defaults.stringArray(forKey: "folds") == ["you"])
    }

    @Test func aStagedLaunchNeitherShowsNorSpendsTheFirstLook() {
        let name = "midgar.sidebar.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defer { defaults.removePersistentDomain(forName: name) }
        let staged = MidgarSidebarMemory(configuration: MidgarSidebarConfiguration(foundKey: "found", isStaged: { true }), defaults: defaults)
        #expect(!staged.owesFirstLook)
        staged.found()
        #expect(!defaults.bool(forKey: "found"))
        let quiet = MidgarSidebarMemory(configuration: MidgarSidebarConfiguration(peeks: false, foundKey: "found"), defaults: defaults)
        #expect(!quiet.owesFirstLook)
    }

    /// A shelf's own items are found by id and redrawn like any other, and their pictures count among the content's.
    @Test func findsAndRedrawsWhatSitsOnAShelf() {
        func shelved(_ subtitle: String?) -> MidgarSidebarContent {
            MidgarSidebarContent(sections: [MidgarSidebarSection(id: "recent", title: "Recent", items: [
                .shelf("recent", title: "Recent", items: [
                    .row("album.1", title: "OK Computer", symbol: "music.note", art: MidgarSidebarArt("c1", shape: .cover), subtitle: subtitle),
                    .row("album.2", title: "Kid A", symbol: "music.note", art: MidgarSidebarArt("c2", shape: .cover)),
                ]),
            ])], footer: MidgarSidebarFooter(text: "1.0", art: MidgarSidebarArt("mark")))
        }
        let before = shelved(nil)
        #expect(before.structure == [["Recent", "recent"]])
        #expect(before.item("album.2")?.title == "Kid A")
        #expect(before.allItems.map(\.id) == ["recent", "album.1", "album.2"])
        #expect(before.allArt == [MidgarSidebarArt("c1", shape: .cover), MidgarSidebarArt("c2", shape: .cover), MidgarSidebarArt("mark")])
        #expect(Set(shelved("Radiohead").redrawn(since: before)) == ["recent", "album.1"])
        #expect(shelved("Radiohead").structure == before.structure)
    }

    /// The standing card is the first of its kind, wherever it is listed, and the same card for as long as its title stays.
    @Test func theStandingCardIsFoundInAnySection() {
        #expect(content().foot == nil)
        func listed(_ title: String) -> MidgarSidebarContent {
            var content = content()
            content.sections.append(MidgarSidebarSection(id: "write", items: [MidgarSidebarItem(id: "write", kind: .standing(Self.standing(title)))]))
            return content
        }
        #expect(listed("Report a Bug").foot?.id == "write")
        #expect(listed("Report a Bug").foot?.title == "Report a Bug")
        #expect(listed("Report a Bug") == listed("Report a Bug"))
        #expect(listed("Write to Me").redrawn(since: listed("Report a Bug")) == ["write"])
    }

    private static func standing(_ title: String) -> MidgarSidebarStanding {
        #if os(iOS)
        MidgarSidebarStanding(title: title) { _ in UIView() }
        #else
        MidgarSidebarStanding(title: title)
        #endif
    }

    /// A tint, a tile, a subtitle or a live mark changes what a row shows, never where it is.
    @Test func aRowsLookRedrawsItInPlace() {
        func listed(_ row: MidgarSidebarItem) -> MidgarSidebarContent {
            MidgarSidebarContent(sections: [MidgarSidebarSection(id: "places", items: [row])])
        }
        let plain = listed(.row("home", title: "Home", symbol: "house"))
        for changed in [
            MidgarSidebarItem.row("home", title: "Home", symbol: "house", tint: MidgarColor(hex: 0xFF0000)),
            .row("home", title: "Home", symbol: "house", symbolStyle: .tile),
            .row("home", title: "Home", symbol: "house", subtitle: "3 new"),
            .row("home", title: "Home", symbol: "house", isLive: true),
        ] {
            #expect(listed(changed).structure == plain.structure)
            #expect(listed(changed).redrawn(since: plain) == ["home"])
        }
    }

    /// A window is one item with the art its view is asked for by, and what goes on in it changes how it is drawn and
    /// never where it is.
    @Test func aWindowIsRedrawnInPlaceAsWhatGoesOnChanges() {
        func listed(_ detail: String?, isLive: Bool = false, art: String = "stage") -> MidgarSidebarContent {
            MidgarSidebarContent(sections: [MidgarSidebarSection(id: "places", items: [
                .window("stage", title: "Stage", symbol: "theatermasks", art: MidgarSidebarArt(art), detail: detail, isLive: isLive),
            ])])
        }
        let quiet = listed(nil)
        #expect(quiet.item("stage")?.title == "Stage")
        #expect(quiet.allArt == [MidgarSidebarArt("stage")])
        for changed in [listed("3 at work"), listed(nil, isLive: true), listed(nil, art: "hall")] {
            #expect(changed.structure == quiet.structure)
            #expect(changed.redrawn(since: quiet) == ["stage"])
        }
        #expect(listed(nil).redrawn(since: quiet).isEmpty)
    }

    @Test func eachShapeHasItsAspect() {
        #expect(MidgarSidebarArt.Shape.allCases.map(\.aspect) == [1, 1, 1, 2.0 / 3, 16.0 / 9])
        #expect(MidgarSidebarArt("a") == MidgarSidebarArt("a", shape: .icon))
        #expect(MidgarSidebarArt("a") != MidgarSidebarArt("a", shape: .circle))
    }
}
