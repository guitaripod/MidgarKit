import Foundation
import MidgarCore

/// Where in an app an offer can appear.
public typealias MidgarOfferPlace = MidgarSignal.OfferPlace

/// Why an offer that reached the app is not shown.
public typealias MidgarOfferReason = MidgarSignal.OfferHeldReason

/// One campaign as Marcus wrote it and the offers service signed it. The app decides on the device whether it is for the person holding it (``MidgarOffersResolver``).
///
/// Reading is lenient where it is safe and strict where it is not. A place, a mood or a symbol this version does not know is left out. A deal or an audience it does not know marks the campaign as not ``isUnderstood``, because showing it to the wrong people is worse than not showing it.
public struct MidgarCampaign: Sendable, Equatable, Identifiable {
    /// Whom a campaign is for. An empty list asks for nothing.
    struct Audience: Sendable, Equatable {
        var tiers: Set<MidgarOfferTier> = [.free, .lapsed]
        var ownsAny: Set<String> = []
        var ownsNone: Set<String> = []
        /// A day, `2026-12-26`. Whoever installed the app before it is meant.
        var installedBefore: String?
        var countries: Set<String> = []
        var languages: Set<String> = []
        var platforms: Set<String> = []
        /// The part of all installs that may see it, from above 0 to 1.
        var share: Double = 1
    }

    /// How often the ribbon may come out for one campaign.
    struct Pace: Sendable, Equatable {
        var perDay = 1
        var inAll = 3
    }

    public let id: String
    let audience: Audience
    /// The last day in the person's own time zone, `2026-12-31`, or nil when it runs until he ends it.
    let until: String?
    let minVersion: String?
    /// Which campaign gets a place two of them want. The lower number wins.
    let order: Int
    public let deal: MidgarOfferDeal
    let places: Set<MidgarOfferPlace>
    public let look: MidgarOfferLook
    let words: [String: MidgarOfferWords]
    let pace: Pace
    /// True for a campaign he has not published. Only a test install that asked for drafts ever holds one, and nothing about it is counted.
    public let isDraft: Bool
    /// False when a newer service wrote something this version cannot honour.
    let isUnderstood: Bool
}

/// What a campaign offers.
public enum MidgarOfferDeal: Sendable, Equatable {
    /// The same thing as `insteadOf`, bought through another product at another price.
    case shelf(product: String, insteadOf: String)
    /// A consumable that unlocks the app for a friend.
    case gift(product: String)
    case link(URL)
    /// A kind of deal this version does not know.
    case unknown

    /// The product the deal sells, or nil when it sells none.
    public var product: String? {
        switch self {
        case .shelf(let product, _), .gift(let product): product
        case .link, .unknown: nil
        }
    }

    /// Every product whose price has to be known before the deal can be shown.
    var products: Set<String> {
        switch self {
        case .shelf(let product, let regular): [product, regular]
        case .gift(let product): [product]
        case .link, .unknown: []
        }
    }
}

/// How an offer looks.
public struct MidgarOfferLook: Sendable, Equatable {
    /// The picture that moves behind the words.
    public enum Atmosphere: String, Sendable, CaseIterable {
        case aurora, embers, stars, still
    }

    /// `#RRGGBB`.
    public let tint: String
    /// An SF Symbol.
    public let symbol: String
    public let atmosphere: Atmosphere
    public let art: [URL]
}

/// One language's words, with the blanks still in them.
struct MidgarOfferWords: Sendable, Equatable, Decodable {
    let title: String
    let body: String
    let action: String
    let detail: String?
}

/// What a person is to an app, as campaigns name it.
public enum MidgarOfferTier: String, Sendable, CaseIterable {
    /// Never paid.
    case free
    /// In a free introductory period.
    case trial
    /// Paid once and has nothing now.
    case lapsed
    /// Pays for a subscription.
    case subscriber
    /// Owns it for good.
    case owner

    /// Someone who pays or paid for good is never met with a crown or a ribbon.
    var isLeftInPeace: Bool {
        self == .subscriber || self == .owner
    }
}

extension MidgarCampaign: Decodable {
    private enum Key: String, CodingKey {
        case id, who, until, minVersion, order, deal, `where`, look, words, pace, draft
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        let who = try Audience.read(from: container, forKey: .who)
        let deal = try MidgarOfferDeal(from: container.superDecoder(forKey: .deal))
        id = try container.decode(String.self, forKey: .id)
        audience = who.audience
        until = try container.decodeIfPresent(String.self, forKey: .until)
        minVersion = try container.decodeIfPresent(String.self, forKey: .minVersion)
        order = try container.decodeIfPresent(Int.self, forKey: .order) ?? 100
        self.deal = deal
        places = Set(try container.decode([String].self, forKey: .where).compactMap(MidgarOfferPlace.init))
        look = try container.decode(MidgarOfferLook.self, forKey: .look)
        words = try container.decode([String: MidgarOfferWords].self, forKey: .words)
        pace = try container.decodeIfPresent(Pace.self, forKey: .pace) ?? Pace()
        isDraft = try container.decodeIfPresent(Bool.self, forKey: .draft) ?? false
        isUnderstood = who.isUnderstood && deal != .unknown
    }
}

/// A key of any name, for finding the ones this version does not know.
private struct AnyKey: CodingKey {
    let stringValue: String
    let intValue: Int? = nil

    init(_ name: String) { stringValue = name }
    init?(stringValue: String) { self.init(stringValue) }
    init?(intValue: Int) { nil }
}

extension MidgarCampaign.Audience {
    private static let known: Set<String> = ["tiers", "ownsAny", "ownsNone", "installedBefore", "countries", "languages", "platforms", "share"]

    /// The audience, and whether this version knows every question it asks.
    static func read<Key: CodingKey>(from parent: KeyedDecodingContainer<Key>, forKey key: Key) throws -> (audience: Self, isUnderstood: Bool) {
        let container = try parent.nestedContainer(keyedBy: AnyKey.self, forKey: key)
        func list(_ name: String) throws -> [String] {
            try container.decodeIfPresent([String].self, forKey: AnyKey(name)) ?? []
        }
        let tiers = try list("tiers")
        let knownTiers = tiers.compactMap(MidgarOfferTier.init)
        let audience = Self(
            tiers: tiers.isEmpty ? [.free, .lapsed] : Set(knownTiers),
            ownsAny: Set(try list("ownsAny")),
            ownsNone: Set(try list("ownsNone")),
            installedBefore: try container.decodeIfPresent(String.self, forKey: AnyKey("installedBefore")),
            countries: Set(try list("countries")),
            languages: Set(try list("languages")),
            platforms: Set(try list("platforms")),
            share: try container.decodeIfPresent(Double.self, forKey: AnyKey("share")) ?? 1
        )
        return (audience, knownTiers.count == tiers.count && container.allKeys.allSatisfy { known.contains($0.stringValue) })
    }
}

extension MidgarCampaign.Pace: Decodable {}

extension MidgarOfferDeal: Decodable {
    private enum Key: String, CodingKey {
        case kind, product, insteadOf, url
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        switch try container.decode(String.self, forKey: .kind) {
        case "shelf":
            self = .shelf(product: try container.decode(String.self, forKey: .product), insteadOf: try container.decode(String.self, forKey: .insteadOf))
        case "gift":
            self = .gift(product: try container.decode(String.self, forKey: .product))
        case "link":
            self = .link(try container.decode(URL.self, forKey: .url))
        default:
            self = .unknown
        }
    }
}

extension MidgarOfferLook: Decodable {
    private enum Key: String, CodingKey {
        case tint, symbol, atmosphere, art
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        tint = try container.decode(String.self, forKey: .tint)
        symbol = try container.decode(String.self, forKey: .symbol)
        atmosphere = Atmosphere(rawValue: try container.decodeIfPresent(String.self, forKey: .atmosphere) ?? "") ?? .still
        art = try container.decodeIfPresent([URL].self, forKey: .art) ?? []
    }
}
