import Foundation

/// What a Midgar sidebar lists, from top to bottom: who or what the app is about, then sections of items, then a foot.
/// The app builds it; the sidebar draws it. Every item's `id` is where it goes, in the app's own words, and is unique
/// in the content.
public struct MidgarSidebarContent: Hashable, Sendable {
    public var header: MidgarSidebarHeader?
    public var sections: [MidgarSidebarSection]
    public var footer: MidgarSidebarFooter?

    public init(header: MidgarSidebarHeader? = nil, sections: [MidgarSidebarSection] = [], footer: MidgarSidebarFooter? = nil) {
        self.header = header
        self.sections = sections
        self.footer = footer
    }

    /// Each section as its title (or an empty string) followed by its item ids. Two contents of the same structure show
    /// the same cells in the same places, so the list keeps its folds and scroll position and only redraws.
    public var structure: [[String]] {
        sections.map { [$0.title ?? ""] + $0.items.map(\.id) }
    }

    public func item(_ id: String) -> MidgarSidebarItem? {
        sections.lazy.flatMap(\.items).first { $0.id == id }
    }

    /// Every item by its id; the first wins where an id repeats.
    public var itemsByID: [String: MidgarSidebarItem] {
        Dictionary(sections.flatMap(\.items).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// The ids of the items that are in both `earlier` and this content but show something else now: another badge, a
    /// lock that came or went, a lead further in, a status that changed. A list that keeps an item's cell draws these
    /// again.
    public func redrawn(since earlier: MidgarSidebarContent) -> [String] {
        let before = earlier.itemsByID
        return sections.flatMap(\.items).compactMap { item in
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

    public static func row(_ id: String, title: String, symbol: String, badge: String? = nil, art: MidgarSidebarArt? = nil, spokenLabel: String? = nil, access: Access = .open) -> MidgarSidebarItem {
        MidgarSidebarItem(id: id, kind: .row(MidgarSidebarRow(title: title, symbol: symbol, badge: badge, art: art, spokenLabel: spokenLabel)), access: access)
    }

    /// The name VoiceOver and the lock use for the item.
    public var title: String {
        switch kind {
        case .row(let row): row.title
        case .lead(let lead): lead.title
        case .status(let status): status.title
        case .offer(let offer): offer.title
        }
    }
}

/// A row as the system's sidebar draws one: a symbol and a title, and a short badge at its end.
public struct MidgarSidebarRow: Hashable, Sendable {
    public var title: String
    /// An SF Symbol name.
    public var symbol: String
    /// A count or a word at the row's end: "3", "Beta".
    public var badge: String?
    /// A picture drawn in place of the symbol in an app icon's shape, as the iPad's sidebar draws an app's own icon;
    /// the symbol stands in until it arrives.
    public var art: MidgarSidebarArt?
    /// What VoiceOver reads instead of the title, when the title alone says too little.
    public var spokenLabel: String?

    public init(title: String, symbol: String, badge: String? = nil, art: MidgarSidebarArt? = nil, spokenLabel: String? = nil) {
        self.title = title
        self.symbol = symbol
        self.badge = badge
        self.art = art
        self.spokenLabel = spokenLabel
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

    public init(
        action: String, actionSymbol: String = "play.fill", title: String, detail: String? = nil, progress: Double? = nil,
        art: MidgarSidebarArt? = nil, shape: Shape = .wide, placeholderSymbol: String? = nil, spokenLabel: String? = nil,
        spokenValue: String? = nil
    ) {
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

    public init(symbol: String, health: Health? = nil, title: String, status: String, isAlarming: Bool = false, tallies: [String] = [], spokenLabel: String? = nil) {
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

    public init(symbol: String, title: String, body: String, action: String, spokenLabel: String? = nil, spokenValue: String? = nil) {
        self.symbol = symbol
        self.title = title
        self.body = body
        self.action = action
        self.spokenLabel = spokenLabel ?? action
        self.spokenValue = spokenValue ?? "\(title). \(body)"
    }
}

/// The head of the sidebar: whose it is, or the app over the plan the person is on. A tap opens the account or Settings.
public struct MidgarSidebarHeader: Hashable, Sendable {
    public var name: String
    public var subtitle: String
    /// A picture for the avatar; without one, the name's initials on the app's accent.
    public var avatar: MidgarSidebarArt?
    public var spokenLabel: String

    public init(name: String, subtitle: String, avatar: MidgarSidebarArt? = nil, spokenLabel: String? = nil) {
        self.name = name
        self.subtitle = subtitle
        self.avatar = avatar
        self.spokenLabel = spokenLabel ?? name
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

    public init(text: String, symbol: String? = nil, art: MidgarSidebarArt? = nil, spokenLabel: String? = nil, spokenValue: String? = nil) {
        self.text = text
        self.symbol = symbol
        self.art = art
        self.spokenLabel = spokenLabel ?? text
        self.spokenValue = spokenValue
    }
}

/// A picture the app hands over when the sidebar asks for it by `key`: the sidebar never fetches anything itself.
public struct MidgarSidebarArt: Hashable, Sendable {
    public var key: String

    public init(_ key: String) {
        self.key = key
    }
}
