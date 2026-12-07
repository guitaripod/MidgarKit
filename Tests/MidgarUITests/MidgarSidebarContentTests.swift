import Foundation
import Testing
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
}
