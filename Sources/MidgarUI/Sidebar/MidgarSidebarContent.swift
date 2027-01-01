import Foundation
import MidgarStage

/// What a Midgar sidebar lists, from top to bottom: who or what the app is about, then sections of items, then a foot.
/// The app builds it; the sidebar draws it. Every item's `id` is where it goes, in the app's own words, and is unique
/// in the content.
public struct MidgarSidebarContent: Hashable, Sendable {
    public var header: MidgarSidebarHeader?
    public var sections: [MidgarSidebarSection]
    public var footer: MidgarSidebarFooter?
    /// The look of the tier the person owns, glowing at the panel's floor behind the foot without taking any of the list's
    /// room. It shows only while no ``MidgarSidebarItem/Kind/premium(_:)`` item is listed, since one of those is fused
    /// into the panel's top instead, wherever its section lists it.
    public var floor: MidgarHeroLook?
    /// What moves across the panel's very top, edge to edge behind the head, as the name the delegate is asked for its
    /// view by (`sidebar(_:liveViewFor:)`). It is a picture and never a way in. It shows only while no
    /// ``MidgarSidebarItem/Kind/premium(_:)`` item is listed, which takes the same place.
    public var canopy: MidgarSidebarArt?

    public init(
        header: MidgarSidebarHeader? = nil, sections: [MidgarSidebarSection] = [], footer: MidgarSidebarFooter? = nil,
        floor: MidgarHeroLook? = nil, canopy: MidgarSidebarArt? = nil
    ) {
        self.header = header
        self.sections = sections
        self.footer = footer
        self.floor = floor
        self.canopy = canopy
    }

    /// The tier fused into the panel's top: the first premium item listed, taken out of its section.
    public var crown: MidgarSidebarItem? {
        sections.lazy.flatMap(\.items).first { if case .premium = $0.kind { true } else { false } }
    }

    /// The card standing at the panel's foot: the first standing item listed, taken out of its section.
    public var foot: MidgarSidebarItem? {
        sections.lazy.flatMap(\.items).first { if case .standing = $0.kind { true } else { false } }
    }

    /// Each section as its title (or an empty string) followed by its item ids. Two contents of the same structure show
    /// the same cells in the same places, so the list keeps its folds and scroll position and only redraws.
    public var structure: [[String]] {
        sections.map { [$0.title ?? ""] + $0.items.map(\.id) }
    }

    /// The item `id`, a shelf's own items included.
    public func item(_ id: String) -> MidgarSidebarItem? {
        allItems.first { $0.id == id }
    }

    /// Every item by its id, a shelf's own items included; the first wins where an id repeats.
    public var itemsByID: [String: MidgarSidebarItem] {
        Dictionary(allItems.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Every item from top to bottom, each shelf followed by the items on it.
    public var allItems: [MidgarSidebarItem] {
        sections.flatMap(\.items).flatMap { item -> [MidgarSidebarItem] in
            if case .shelf(let shelf) = item.kind { return [item] + shelf.items }
            return [item]
        }
    }

    /// Every picture the content shows, its header's and its foot's too.
    public var allArt: Set<MidgarSidebarArt> {
        var art = Set(allItems.compactMap(\.art))
        if let avatar = header?.avatar { art.insert(avatar) }
        if let mark = footer?.art { art.insert(mark) }
        return art
    }

    /// The ids of the items that are in both `earlier` and this content but show something else now: another badge, a
    /// lock that came or went, a lead further in, a status that changed. A list that keeps an item's cell draws these
    /// again.
    public func redrawn(since earlier: MidgarSidebarContent) -> [String] {
        let before = earlier.itemsByID
        return allItems.compactMap { item in
            guard let old = before[item.id], old != item else { return nil }
            return item.id
        }
    }
}

public struct MidgarSidebarSection: Identifiable, Hashable, Sendable {
    /// The section's name, kept with its folded state across launches: `library`, `you`.
    public var id: String
    /// The heading that folds the section; nil for a section that always shows and has no heading.
    public var title: String?
    public var items: [MidgarSidebarItem]

    public init(id: String, title: String? = nil, items: [MidgarSidebarItem]) {
        self.id = id
        self.title = title
        self.items = items
    }
}

/// One entry of the sidebar: a row like the system's sidebar draws, or one of the cards.
public struct MidgarSidebarItem: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case row(MidgarSidebarRow)
        /// The one thing to carry on with: what is playing, the lesson in hand, the draft to finish.
        case lead(MidgarSidebarLead)
        /// Something the person has set up or paid for, at a glance: a server, a sync, a balance, a plan.
        case status(MidgarSidebarStatus)
        /// Something worth having that the person does not have yet, with the action that gets it.
        case offer(MidgarSidebarOffer)
        /// The app's top tier, sold on the stage its paywall opens on: a moving hero, the tier's name, a headline, a line
        /// on what it holds and an action across the panel, fused into the panel's top behind the head wherever its
        /// section lists it. One per sidebar, for someone who does not have it; someone who does gets the content's
        /// ``MidgarSidebarContent/floor`` instead.
        case premium(MidgarSidebarPremium)
        /// A line of pictures to pick up from: the albums played last, the films half watched, the people written to.
        case shelf(MidgarSidebarShelf)
        /// Something of the app's that moves, across the panel: a game under way, a camera, a map with somebody on it.
        case window(MidgarSidebarWindow)
        /// A card of the app's own that stands still at the panel's foot under the list, wherever its section lists it.
        /// One per sidebar.
        case standing(MidgarSidebarStanding)
    }

    public enum Access: Hashable, Sendable {
        case open
        /// The item needs a purchase this person does not have: it shows a lock, and a tap goes to the app's purchase
        /// screen instead. `feature` is the app's own name for what is locked, handed back with the tap.
        case locked(feature: String)

        public var isLocked: Bool {
            if case .locked = self { return true }
            return false
        }
    }

    /// Where the item goes, in the app's own words: `home`, `library.3`. Its accessibility identifier is `sidebar.<id>`.
    public var id: String
    public var kind: Kind
    public var access: Access

    public init(id: String, kind: Kind, access: Access = .open) {
        self.id = id
        self.kind = kind
        self.access = access
    }

    public static func row(
        _ id: String, title: String, symbol: String, badge: String? = nil, art: MidgarSidebarArt? = nil, spokenLabel: String? = nil,
        access: Access = .open, tint: MidgarColor? = nil, symbolStyle: MidgarSidebarRow.SymbolStyle = .plain, subtitle: String? = nil,
        isLive: Bool = false
    ) -> MidgarSidebarItem {
        let row = MidgarSidebarRow(
            title: title, symbol: symbol, badge: badge, art: art, spokenLabel: spokenLabel, tint: tint, symbolStyle: symbolStyle,
            subtitle: subtitle, isLive: isLive
        )
        return MidgarSidebarItem(id: id, kind: .row(row), access: access)
    }

    /// A shelf of `items`, each a row, drawn as pictures side by side.
    public static func shelf(_ id: String, title: String, items: [MidgarSidebarItem]) -> MidgarSidebarItem {
        MidgarSidebarItem(id: id, kind: .shelf(MidgarSidebarShelf(title: title, items: items)))
    }

    /// A window onto what `art` stands for, which the app hands the sidebar a moving view of.
    public static func window(
        _ id: String, title: String, symbol: String, art: MidgarSidebarArt, detail: String? = nil, spokenLabel: String? = nil,
        aspect: Double = MidgarSidebarWindow.wide, isLive: Bool = false, access: Access = .open
    ) -> MidgarSidebarItem {
        let window = MidgarSidebarWindow(
            title: title, symbol: symbol, art: art, detail: detail, spokenLabel: spokenLabel, aspect: aspect, isLive: isLive)
        return MidgarSidebarItem(id: id, kind: .window(window), access: access)
    }

    /// The name VoiceOver and the lock use for the item.
    public var title: String {
        switch kind {
        case .row(let row): row.title
        case .lead(let lead): lead.title
        case .status(let status): status.title
        case .offer(let offer): offer.title
        case .premium(let premium): premium.title
        case .shelf(let shelf): shelf.title
        case .window(let window): window.title
        case .standing(let standing): standing.title
        }
    }

    /// The picture the item shows, if it has one of its own.
    public var art: MidgarSidebarArt? {
        switch kind {
        case .row(let row): row.art
        case .lead(let lead): lead.art
        case .window(let window): window.art
        case .status, .offer, .premium, .shelf, .standing: nil
        }
    }
}

/// A row as the system's sidebar draws one: a symbol and a title, and a short badge at its end. A row with a subtitle
/// is a row of media: two lines beside a larger picture, as a playlist, a chat or a film is listed.
public struct MidgarSidebarRow: Hashable, Sendable {
    /// How the symbol is drawn.
    public enum SymbolStyle: String, Hashable, Sendable {
        /// The glyph alone, in the tint, as the system's sidebar draws a row's symbol.
        case plain
        /// A white glyph on a rounded tile of the tint, as Settings marks each of its places.
        case tile
    }

    public var title: String
    /// An SF Symbol name.
    public var symbol: String
    /// A count or a word at the row's end: "3", "Beta".
    public var badge: String?
    /// A picture drawn in place of the symbol, in its own shape (an app's icon, a cover, a face, a poster, a still); the
    /// symbol stands in until it arrives.
    public var art: MidgarSidebarArt?
    /// What VoiceOver reads instead of the title, when the title alone says too little.
    public var spokenLabel: String?
    /// The symbol's colour, such as a service's own: nil draws it in the app's accent.
    public var tint: MidgarColor?
    public var symbolStyle: SymbolStyle
    /// A second line under the title: who sings it, how many there are, the last thing said.
    public var subtitle: String?
    /// Something runs in it now: a song playing, an agent at work, a download under way. A moving mark at the row's end
    /// says so, still with Reduce Motion on, and VoiceOver hears it.
    public var isLive: Bool

    public init(
        title: String, symbol: String, badge: String? = nil, art: MidgarSidebarArt? = nil, spokenLabel: String? = nil,
        tint: MidgarColor? = nil, symbolStyle: SymbolStyle = .plain, subtitle: String? = nil, isLive: Bool = false
    ) {
        self.title = title
        self.symbol = symbol
        self.badge = badge
        self.art = art
        self.spokenLabel = spokenLabel
        self.tint = tint
        self.symbolStyle = symbolStyle
        self.subtitle = subtitle
        self.isLive = isLive
    }
}

/// A line of pictures under a section's heading, each one an item to go to: a cover, a poster, a face, a still. Only
/// rows sit on a shelf; each shows its picture in its shape (its symbol on a tile until the picture arrives), its title
/// under it, and its lock or its live mark. A shelf holds as many as fit across the panel: two stills, three covers or
/// faces, four posters, and two of anything at the accessibility text sizes; the rest are left off.
public struct MidgarSidebarShelf: Hashable, Sendable {
    /// What VoiceOver calls the shelf: "Recently Played".
    public var title: String
    public var items: [MidgarSidebarItem]

    public init(title: String, items: [MidgarSidebarItem]) {
        self.title = title
        self.items = items
    }
}

/// A window onto something of the app's that goes on now, as wide as the panel: a view the app draws and moves itself,
/// asked for through `sidebar(_:liveViewFor:)`, with its symbol, its name and a line on what goes on over its foot. The
/// app draws only while the panel is out and the window is in sight.
public struct MidgarSidebarWindow: Hashable, Sendable {
    public var title: String
    /// The SF Symbol before the title.
    public var symbol: String
    /// What the window looks onto. The delegate's view for it moves behind the glass; its picture stands there while
    /// there is no view.
    public var art: MidgarSidebarArt
    /// What goes on in it now: "3 working", "Sofia is on her way".
    public var detail: String?
    /// What VoiceOver reads instead of the title, when the title alone says too little.
    public var spokenLabel: String?
    /// Width over height.
    public var aspect: Double
    /// Something runs in it now: a moving mark at the foot says so, still with Reduce Motion on, and VoiceOver hears it.
    public var isLive: Bool

    /// Twice as wide as it is tall, which leaves the places under it in sight.
    public static let wide = 2.0

    public init(
        title: String, symbol: String, art: MidgarSidebarArt, detail: String? = nil, spokenLabel: String? = nil, aspect: Double = MidgarSidebarWindow.wide,
        isLive: Bool = false
    ) {
        self.title = title
        self.symbol = symbol
        self.art = art
        self.detail = detail
        self.spokenLabel = spokenLabel
        self.aspect = aspect
        self.isLive = isLive
    }
}

/// A card with a still, what a tap does, a title and a detail: "▶ Resume", "Severance", "S2 · E4 · 33 min left".
public struct MidgarSidebarLead: Hashable, Sendable {
    /// The still's shape, as the picture has it: a frame of a film, or a cover.
    public enum Shape: String, Hashable, Sendable {
        case wide
        case square
    }

    /// What a tap does: "Resume", "Play", "Continue".
    public var action: String
    /// The SF Symbol before the action, `play.fill` unless the action is something else.
    public var actionSymbol: String
    public var title: String
    public var detail: String?
    /// How far in, from 0 to 1, drawn along the still's foot; nil for something not started.
    public var progress: Double?
    public var art: MidgarSidebarArt?
    public var shape: Shape
    /// The SF Symbol the still shows while it has no picture, such as a note for a song without a cover.
    public var placeholderSymbol: String?
    public var spokenLabel: String
    /// What VoiceOver reads after the label: the detail, or how far in when there is none ("42%").
    public var spokenValue: String?
    /// The colour of the action and of how far in, such as the colour of what plays: nil draws them in the accent.
    public var tint: MidgarColor?
    /// Whether it is under way right now, such as a song playing: the action's mark moves, still with Reduce Motion on.
    public var isLive: Bool

    public init(
        action: String, actionSymbol: String = "play.fill", title: String, detail: String? = nil, progress: Double? = nil,
        art: MidgarSidebarArt? = nil, shape: Shape = .wide, placeholderSymbol: String? = nil, spokenLabel: String? = nil,
        spokenValue: String? = nil, tint: MidgarColor? = nil, isLive: Bool = false
    ) {
        self.tint = tint
        self.isLive = isLive
        self.action = action
        self.actionSymbol = actionSymbol
        self.title = title
        self.detail = detail
        self.progress = progress
        self.art = art
        self.shape = shape
        self.placeholderSymbol = placeholderSymbol
        self.spokenLabel = spokenLabel ?? "\(action) \(title)"
        self.spokenValue = spokenValue ?? detail ?? progress.map { min(max($0, 0), 1).formatted(.percent.precision(.fractionLength(0))) }
    }
}

/// A card for something at a glance: a tile with a symbol and how it is, a name, a status line and what it has done.
public struct MidgarSidebarStatus: Hashable, Sendable {
    public enum Health: String, Hashable, Sendable {
        /// Being asked; a grey dot.
        case asking
        /// A green dot.
        case good
        /// A red dot.
        case trouble
    }

    public var symbol: String
    /// The dot at the tile's corner; nil draws none.
    public var health: Health?
    public var title: String
    public var status: String
    /// Draws the status line in the destructive colour: a server not answering, a balance at zero.
    public var isAlarming: Bool
    /// At most two short facts, joined by a middle dot: "1,284 episodes matched".
    public var tallies: [String]
    public var spokenLabel: String
    /// The tile's colour: nil draws it in the accent.
    public var tint: MidgarColor?
    /// The person's ring of light, turning in the tile's place: one strand for them and one for each friend they brought. The words say the same, since VoiceOver hears nothing of it.
    public var ring: MidgarRingLook?

    public init(
        symbol: String, health: Health? = nil, title: String, status: String, isAlarming: Bool = false, tallies: [String] = [],
        spokenLabel: String? = nil, tint: MidgarColor? = nil, ring: MidgarRingLook? = nil
    ) {
        self.tint = tint
        self.ring = ring
        self.symbol = symbol
        self.health = health
        self.title = title
        self.status = status
        self.isAlarming = isAlarming
        self.tallies = tallies
        self.spokenLabel = spokenLabel ?? ([title, status] + tallies).joined(separator: ", ")
    }
}

/// A card that offers something: a tile, a headline that names one concrete benefit, a line on it and an action.
public struct MidgarSidebarOffer: Hashable, Sendable {
    public var symbol: String
    public var title: String
    public var body: String
    /// The capsule's word: "Set Up", "Try Free".
    public var action: String
    public var spokenLabel: String
    public var spokenValue: String
    /// The tile's colour: nil draws it in the accent. The action stays in the accent, the app's own colour for doing.
    public var tint: MidgarColor?

    public init(
        symbol: String, title: String, body: String, action: String, spokenLabel: String? = nil, spokenValue: String? = nil,
        tint: MidgarColor? = nil
    ) {
        self.tint = tint
        self.symbol = symbol
        self.title = title
        self.body = body
        self.action = action
        self.spokenLabel = spokenLabel ?? action
        self.spokenValue = spokenValue ?? "\(title). \(body)"
    }
}

/// A card that sells the app's top tier on a stage: the hero every Midgar paywall opens on (`MidgarHeroView`), lit by
/// `look` and hanging `cards`, with the tier's name and mark over it, then a headline, a line on what it holds, an
/// action across the card and the price under it. The card is dark in every appearance, as a stage is. Cards with a
/// caption make a tour, as the paywall's hero does: the line under the headline names what the card in front shows, and
/// changes as the hand moves on.
public struct MidgarSidebarPremium: Hashable, Sendable {
    /// A picture the stage hangs, asked for by its key like every picture in the sidebar and handed over whole.
    public struct Card: Hashable, Sendable {
        public var art: MidgarSidebarArt
        /// True for a picture with a shape of its own on a clear ground, such as a flame or a figure: it hangs without a
        /// card's edge and corners.
        public var isCutout: Bool
        /// What the card shows, said under the headline while it is in front: "Every Picture of the Day since 1995".
        public var caption: String?

        public init(_ art: MidgarSidebarArt, isCutout: Bool = false, caption: String? = nil) {
            self.art = art
            self.isCutout = isCutout
            self.caption = caption
        }
    }

    /// What the tier costs while an offer is on.
    public struct Price: Hashable, Sendable {
        /// What it costs now: "€4.99".
        public var now: String
        /// The regular price, drawn struck through before it, or nil when the offer has none.
        public var regular: String?

        public init(now: String, regular: String? = nil) {
            self.now = now
            self.regular = regular
        }
    }

    /// The tier's name over the stage: "Founding Member", "Crucible Pro".
    public var name: String
    /// The SF Symbol before the name, and the card the stage hangs while none of `cards` has a picture.
    public var symbol: String
    public var title: String
    public var body: String
    /// The action's word: "Try It On", "See Pro".
    public var action: String
    /// The line under the action, such as the price: "$9.99 once, yours for good".
    public var detail: String?
    /// The price the action leads to while an offer is on, on a line of its own over `detail`.
    public var price: Price?
    /// The campaign whose words the tier wears, or nil when it wears the app's own.
    package var campaign: String?
    public var look: MidgarHeroLook
    public var cards: [Card]
    /// The colour of the name's mark, the card's edge and the action: nil draws them in the accent.
    public var tint: MidgarColor?
    public var spokenLabel: String
    public var spokenValue: String

    public init(
        name: String, symbol: String, title: String, body: String, action: String, detail: String? = nil, look: MidgarHeroLook,
        cards: [Card] = [], tint: MidgarColor? = nil, spokenLabel: String? = nil, spokenValue: String? = nil
    ) {
        self.name = name
        self.symbol = symbol
        self.title = title
        self.body = body
        self.action = action
        self.detail = detail
        self.look = look
        self.cards = cards
        self.tint = tint
        self.spokenLabel = spokenLabel ?? "\(action), \(name)"
        let captions = cards.compactMap(\.caption)
        self.spokenValue = spokenValue ?? ([title] + (captions.isEmpty ? [body] : captions) + (detail.map { [$0] } ?? [])).joined(separator: ". ")
    }

    /// Whether the line under the headline tours the cards rather than saying `body`.
    public var tours: Bool { cards.contains { $0.caption != nil } }

    /// The caption of the card hung as `id`, the first card's when no card has that id.
    public func caption(of id: String?) -> String? {
        cards.first { $0.art.key == id }?.caption ?? cards.compactMap(\.caption).first
    }
}

/// The head of the sidebar: whose it is, or the app over the plan the person is on. A tap opens the account or Settings.
public struct MidgarSidebarHeader: Hashable, Sendable {
    public var name: String
    public var subtitle: String
    /// A picture for the avatar; without one, the name's initials on the app's accent.
    public var avatar: MidgarSidebarArt?
    public var spokenLabel: String
    /// Small symbols before the chevron for what is off but not worth a card, such as a machine that was signed out.
    public var marks: [MidgarSidebarMark]

    public init(
        name: String, subtitle: String, avatar: MidgarSidebarArt? = nil, spokenLabel: String? = nil, marks: [MidgarSidebarMark] = []
    ) {
        self.marks = marks
        self.name = name
        self.subtitle = subtitle
        self.avatar = avatar
        self.spokenLabel = spokenLabel ?? name
    }
}

/// A small symbol at the end of the sidebar's head.
public struct MidgarSidebarMark: Hashable, Sendable {
    /// An SF Symbol name.
    public var symbol: String
    /// What VoiceOver reads for it, after the header's own lines.
    public var spokenLabel: String
    /// The symbol's colour: nil draws it as the subtitle is drawn.
    public var tint: MidgarColor?

    public init(symbol: String, spokenLabel: String, tint: MidgarColor? = nil) {
        self.symbol = symbol
        self.spokenLabel = spokenLabel
        self.tint = tint
    }
}

/// The foot of the sidebar: the app's mark and version, which opens About.
public struct MidgarSidebarFooter: Hashable, Sendable {
    public var text: String
    /// The mark before the text, an SF Symbol name used when `art` gives no picture.
    public var symbol: String?
    public var art: MidgarSidebarArt?
    public var spokenLabel: String
    public var spokenValue: String?
    /// The symbol's colour: nil draws it as the footnote is drawn.
    public var tint: MidgarColor?

    public init(
        text: String, symbol: String? = nil, art: MidgarSidebarArt? = nil, spokenLabel: String? = nil, spokenValue: String? = nil,
        tint: MidgarColor? = nil
    ) {
        self.tint = tint
        self.text = text
        self.symbol = symbol
        self.art = art
        self.spokenLabel = spokenLabel ?? text
        self.spokenValue = spokenValue
    }
}

/// A picture the app hands over when the sidebar asks for it by `key`: the sidebar never fetches anything itself. The
/// sidebar crops, shrinks, rounds and decodes it off the main thread to the size of the place it is shown in, once,
/// and keeps it while it is listed, so the app may hand over a picture of any size and a scroll never decodes one.
public struct MidgarSidebarArt: Hashable, Sendable {
    /// The picture's shape where a row or a shelf shows it. A lead keeps its own shape, and an avatar is always round.
    public enum Shape: String, Hashable, Sendable, CaseIterable {
        /// An app's icon: a square with an icon's corners.
        case icon
        /// An album's or a playlist's cover: a square with small corners.
        case cover
        /// A person or an account.
        case circle
        /// A film's or a book's cover, two wide and three tall.
        case poster
        /// A frame of a film or a photo, sixteen wide and nine tall.
        case wide

        /// Width over height.
        public var aspect: Double {
            switch self {
            case .icon, .cover, .circle: 1
            case .poster: 2.0 / 3
            case .wide: 16.0 / 9
            }
        }
    }

    public var key: String
    public var shape: Shape

    public init(_ key: String, shape: Shape = .icon) {
        self.key = key
        self.shape = shape
    }
}
