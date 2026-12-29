import Foundation

/// Somewhere an app can go: a tab, a row of the system's sidebar, a row of the phone's. An app names each of its places
/// once and builds all three from it, so they never disagree on a word, a symbol or an id.
public struct MidgarPlace: Identifiable, Hashable, Sendable {
    /// Where it is, in the app's own words: `home`, `library.albums`. It is the tab's identifier and the sidebar item's id.
    public var id: String
    public var title: String
    /// An SF Symbol name.
    public var symbol: String
    /// The symbol a tab bar draws while the place is in front; nil leaves it to the system.
    public var selectedSymbol: String?
    /// The symbol's colour in the phone's sidebar; nil draws it in the app's accent.
    public var tint: MidgarColor?

    public init(id: String, title: String, symbol: String, selectedSymbol: String? = nil, tint: MidgarColor? = nil) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.selectedSymbol = selectedSymbol
        self.tint = tint
    }
}

/// Places under a heading of their own, which a sidebar can fold.
public struct MidgarPlaceSection: Identifiable, Hashable, Sendable {
    public var heading: MidgarPlace
    public var places: [MidgarPlace]
    /// Whether the system's sidebar starts with the section folded (iOS 26.1 and later).
    public var startsFolded: Bool

    public var id: String { heading.id }

    public init(_ heading: MidgarPlace, places: [MidgarPlace], startsFolded: Bool = false) {
        self.heading = heading
        self.places = places
        self.startsFolded = startsFolded
    }
}

extension MidgarSidebarItem {
    /// The phone's sidebar row for a place, under the same id, word, symbol and colour as its tab.
    public static func row(
        _ place: MidgarPlace, badge: String? = nil, art: MidgarSidebarArt? = nil, spokenLabel: String? = nil, access: Access = .open,
        symbolStyle: MidgarSidebarRow.SymbolStyle = .plain, subtitle: String? = nil, isLive: Bool = false
    ) -> MidgarSidebarItem {
        .row(
            place.id, title: place.title, symbol: place.symbol, badge: badge, art: art, spokenLabel: spokenLabel, access: access,
            tint: place.tint, symbolStyle: symbolStyle, subtitle: subtitle, isLive: isLive)
    }
}
