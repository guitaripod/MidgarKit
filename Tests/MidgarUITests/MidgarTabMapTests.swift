import Testing
@testable import MidgarUI

struct MidgarTabMapTests {
    private static func place(_ id: String) -> MidgarPlace { MidgarPlace(id: id, title: id.capitalized, symbol: "star") }

    private func map(bar: [String] = ["home", "films", "live"]) -> MidgarTabMap {
        MidgarTabMap(
            bar: bar, places: ["home", "live", "money", "films"].map(Self.place),
            sections: [MidgarPlaceSection(Self.place("insights"), places: ["people", "records"].map(Self.place))],
            parents: ["people": "money", "records": "live"])
    }

    @Test func theBarKeepsItsOwnOrderAndTheRestThatOfTheList() {
        #expect(map().bar.map(\.id) == ["home", "films", "live"])
        #expect(map().rest.map(\.id) == ["money"])
        #expect(map().listedIDs == ["home", "films", "live", "money", "insights", "people", "records"])
    }

    /// Moving a place on or off the bar is one word, and nothing is lost or listed twice by it.
    @Test func aSwapOnTheBarLosesNoPlace() {
        let before = map(), after = map(bar: ["home", "money", "live"])
        #expect(after.rest.map(\.id) == ["films"])
        #expect(Set(before.listedIDs) == Set(after.listedIDs) && after.listedIDs.count == before.listedIDs.count)
        #expect(after.route(to: "people") == .init(tab: "money", pushes: ["people"]))
    }

    @Test func aPlaceOffTheBarOpensOverTheTabItsParentsLeadTo() {
        #expect(map().route(to: "live") == .init(tab: "live"))
        #expect(map().route(to: "money") == .init(tab: "home", pushes: ["money"]))
        #expect(map().route(to: "people") == .init(tab: "home", pushes: ["money", "people"]))
        #expect(map().route(to: "records") == .init(tab: "live", pushes: ["records"]))
    }

    @Test func parentsInACircleStillEndOnATab() {
        let circle = MidgarTabMap(bar: ["home"], places: ["home", "a", "b"].map(Self.place), parents: ["a": "b", "b": "a"])
        #expect(circle.route(to: "a").tab == "home")
        #expect(circle.route(to: "a").pushes.last == "a")
    }

    @Test func aPlacesRowIsItsTab() {
        let place = MidgarPlace(id: "live", title: "Live", symbol: "waveform", tint: MidgarColor(hex: 0xFF0000))
        #expect(MidgarSidebarItem.row(place, badge: "3") == .row("live", title: "Live", symbol: "waveform", badge: "3", tint: place.tint))
    }
}
