import Foundation

/// Which of an app's places stand on the tab bar and which only in a sidebar. The app lists its places once, in the
/// sidebar's order, and names those on the bar: moving a place on or off the bar is a change to that one list, and both
/// sidebars, the way to each screen and the tests follow.
public struct MidgarTabMap: Hashable, Sendable {
    /// A tab to bring forward, and the places to open over its first screen, outermost first.
    public struct Route: Hashable, Sendable {
        public var tab: String
        public var pushes: [String]

        public init(tab: String, pushes: [String] = []) {
            self.tab = tab
            self.pushes = pushes
        }
    }

    /// As many tabs as a phone's bar shows before it folds the rest into More.
    public static let barLimit = 5

    /// The places on the bar, in its order.
    public let bar: [MidgarPlace]
    /// The places a sidebar lists under the bar's, in the order the app listed them.
    public let rest: [MidgarPlace]
    /// The sidebar's sections under those.
    public let sections: [MidgarPlaceSection]
    private let parents: [String: String]

    /// `bar` names places of `places` by id. `parents` says from which place another opens where no sidebar lists it, so
    /// Back leads there; a place without one opens from the first tab.
    public init(bar: [String], places: [MidgarPlace], sections: [MidgarPlaceSection] = [], parents: [String: String] = [:]) {
        let byID = Dictionary(places.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let onBar = Set(bar)
        self.bar = bar.compactMap { byID[$0] }
        self.rest = places.filter { !onBar.contains($0.id) }
        self.sections = sections
        self.parents = parents
        assert(problems.isEmpty && self.bar.count == bar.count, "a tab map that cannot be shown: \(problems), bar \(bar)")
    }

    /// The bar's places, then the rest: what a sidebar lists above its sections.
    public var places: [MidgarPlace] { bar + rest }

    /// Every id a sidebar lists, top to bottom, each section's heading before its places.
    public var listedIDs: [String] {
        places.map(\.id) + sections.flatMap { [$0.id] + $0.places.map(\.id) }
    }

    public func place(_ id: String) -> MidgarPlace? {
        places.first { $0.id == id } ?? sections.lazy.flatMap(\.places).first { $0.id == id }
    }

    /// The way to a place in a window with only the bar: its own tab, or the tab its line of parents starts at.
    public func route(to id: String) -> Route {
        var pushes: [String] = []
        var place = id
        while !bar.contains(where: { $0.id == place }) {
            pushes.insert(place, at: 0)
            guard let parent = parents[place], !pushes.contains(parent) else {
                return Route(tab: bar.first?.id ?? id, pushes: pushes)
            }
            place = parent
        }
        return Route(tab: place, pushes: pushes)
    }

    /// What would keep the map from being shown as listed: no tab at all, more than a bar holds, or an id used twice.
    public var problems: [String] {
        var found: [String] = []
        if bar.isEmpty { found.append("no place is on the bar") }
        if bar.count > Self.barLimit { found.append("\(bar.count) places are on the bar, which holds \(Self.barLimit)") }
        let repeats = Dictionary(grouping: listedIDs, by: { $0 }).filter { $0.value.count > 1 }.keys.sorted()
        if !repeats.isEmpty { found.append("listed twice: \(repeats.joined(separator: ", "))") }
        return found
    }
}
