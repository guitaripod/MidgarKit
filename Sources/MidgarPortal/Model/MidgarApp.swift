import Foundation

/// An Apple platform an app can be installed on.
public enum MidgarPlatform: String, Codable, Sendable, CaseIterable {
    case ios
    case mac
    case tvos
    case vision

    nonisolated(unsafe) static var simulated: MidgarPlatform?

    /// The platform the package is compiled for.
    public static var current: MidgarPlatform {
        if let simulated { return simulated }
        #if os(macOS)
        return .mac
        #elseif os(tvOS)
        return .tvos
        #elseif os(visionOS)
        return .vision
        #else
        return .ios
        #endif
    }

    /// Short label for the badge shown on apps that cannot be installed on this device.
    public var badgeLabel: String {
        switch self {
        case .ios: return "iPhone"
        case .mac: return "Mac"
        case .tvos: return "Apple TV"
        case .vision: return "Vision Pro"
        }
    }
}

/// A single app shown in the Midgar portal, after the curated catalog has been merged with live
/// App Store data for the user's region.
public struct MidgarApp: Identifiable, Hashable, Codable, Sendable {
    public let appId: String
    public let bundleId: String
    public let name: String
    /// The name under the app's icon. The App Store name changes with what people search for and with the country.
    public let called: String?
    public let tagline: String?
    public let genre: String?
    public let accentHex: String?
    public let featured: Bool
    public let order: Int
    public let iconURL: URL?
    /// The app's icon as a solid model, and the sheet with the steps of its turn. `nil` for an app that has no model yet, which shows ``iconURL``.
    let solidURL: URL?
    let turnURL: URL?
    public let screenshotURLs: [URL]
    public let rating: Double?
    public let ratingCount: Int?
    public let formattedPrice: String?
    public let platforms: [MidgarPlatform]
    public let topics: [String]
    public let related: [String]
    public let family: String?
    public let value: Double
    public let scheme: String?
    public let slot: String?
    /// The registry slug of the product, shared by its iPhone and Mac records. The identity service and the ledger name apps by it.
    public let slug: String?
    /// Contextual cross-sell: the moment names this app calls ``Midgar/moment(_:config:)`` with, each mapped to the slug of the related product to offer there.
    public let moments: [String: String]

    public var id: String { appId }

    public init(
        appId: String,
        bundleId: String,
        name: String,
        called: String? = nil,
        tagline: String? = nil,
        genre: String? = nil,
        accentHex: String? = nil,
        featured: Bool = false,
        order: Int = 999,
        iconURL: URL? = nil,
        screenshotURLs: [URL] = [],
        rating: Double? = nil,
        ratingCount: Int? = nil,
        formattedPrice: String? = nil,
        platforms: [MidgarPlatform] = [.ios],
        topics: [String] = [],
        related: [String] = [],
        family: String? = nil,
        value: Double = 0.5,
        scheme: String? = nil,
        slot: String? = nil,
        slug: String? = nil,
        moments: [String: String] = [:]
    ) {
        self.init(
            appId: appId, bundleId: bundleId, name: name, called: called, tagline: tagline, genre: genre, accentHex: accentHex,
            featured: featured, order: order, iconURL: iconURL, solidURL: nil, turnURL: nil, screenshotURLs: screenshotURLs,
            rating: rating, ratingCount: ratingCount, formattedPrice: formattedPrice, platforms: platforms, topics: topics,
            related: related, family: family, value: value, scheme: scheme, slot: slot, slug: slug, moments: moments
        )
    }

    init(
        appId: String,
        bundleId: String,
        name: String,
        called: String?,
        tagline: String?,
        genre: String?,
        accentHex: String?,
        featured: Bool,
        order: Int,
        iconURL: URL?,
        solidURL: URL?,
        turnURL: URL?,
        screenshotURLs: [URL],
        rating: Double?,
        ratingCount: Int?,
        formattedPrice: String?,
        platforms: [MidgarPlatform],
        topics: [String],
        related: [String],
        family: String?,
        value: Double,
        scheme: String?,
        slot: String?,
        slug: String?,
        moments: [String: String]
    ) {
        self.appId = appId
        self.bundleId = bundleId
        self.name = name
        self.called = called
        self.tagline = tagline
        self.genre = genre
        self.accentHex = accentHex
        self.featured = featured
        self.order = order
        self.iconURL = iconURL
        self.solidURL = solidURL
        self.turnURL = turnURL
        self.screenshotURLs = screenshotURLs
        self.rating = rating
        self.ratingCount = ratingCount
        self.formattedPrice = formattedPrice
        self.platforms = platforms
        self.topics = topics
        self.related = related
        self.family = family
        self.value = value
        self.scheme = scheme
        self.slot = slot
        self.slug = slug
        self.moments = moments
    }

    /// Public App Store product page, used as a fallback when in-app presentation is unavailable.
    public var storeURL: URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "apps.apple.com"
        components.path = "/app/id\(appId)"
        return components.url ?? Self.appStoreHome
    }

    /// Where a catalog entry whose id cannot form a product page URL still leads.
    private static let appStoreHome = URL(string: "https://apps.apple.com")!

    /// `true` when the App Store reports a usable rating to display.
    public var hasRating: Bool {
        (ratingCount ?? 0) > 0 && (rating ?? 0) > 0
    }

    /// The stars and how many ratings they come from, such as "4.5 (37)", or `nil` for an app nobody has rated.
    var ratingLabel: String? {
        guard hasRating, let rating, let ratingCount else { return nil }
        return "\(rating.formatted(.number.precision(.fractionLength(1)))) (\(ratingCount.formatted()))"
    }

    /// Price label for the GET pill: `nil`/`"Free"` collapse to "GET".
    public var priceLabel: String {
        guard let price = formattedPrice, !price.isEmpty,
              price.caseInsensitiveCompare("Free") != .orderedSame else {
            return MidgarStrings.get
        }
        return price
    }

    /// First grapheme of the name, used for the monogram fallback when no artwork loads.
    public var monogram: String {
        String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased()
    }

    /// The URL scheme releases 3.0 and 3.1 query. Older apps use their lowercased bundle
    /// identifier; apps whose only scheme is a reserved slot such as `midgar-07` name it as
    /// `scheme` in the catalog.
    public var urlScheme: String { (scheme ?? bundleId).lowercased() }

    /// The lowercased bundle identifier, the scheme every app registered before slots existed.
    var legacyScheme: String { bundleId.lowercased() }

    /// Every scheme the app can be reached by, most specific first: the `slot` it registers
    /// beside its legacy scheme, the `scheme` it registers instead of one, then the lowercased
    /// bundle identifier. Lowercased, without empty entries or duplicates.
    var reachableSchemes: [String] {
        var seen = Set<String>()
        return [slot, scheme, bundleId]
            .compactMap { $0?.lowercased() }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// `true` when the app can be installed on the platform the package is running on.
    public var runsOnThisDevice: Bool { platforms.contains(.current) }

    /// The platform to name on the badge when the app cannot be installed here.
    public var foreignPlatform: MidgarPlatform? {
        runsOnThisDevice ? nil : platforms.first
    }

    /// What people call the app: the name under its icon, else the App Store name up to the first colon or dash.
    public var shortName: String {
        if let called, !called.isEmpty { return called }
        let separators = CharacterSet(charactersIn: ":—–")
        let head = name.components(separatedBy: separators).first ?? name
        let trimmed = head.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? name : trimmed
    }

    private enum CodingKeys: String, CodingKey {
        case appId, bundleId, name, called, tagline, genre, accentHex, featured, order, iconURL, solidURL, turnURL
        case screenshotURLs, rating, ratingCount, formattedPrice, platforms, topics, related
        case family, value, scheme, slot, slug, moments
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            appId: try container.decode(String.self, forKey: .appId),
            bundleId: try container.decode(String.self, forKey: .bundleId),
            name: try container.decode(String.self, forKey: .name),
            called: try container.decodeIfPresent(String.self, forKey: .called),
            tagline: try container.decodeIfPresent(String.self, forKey: .tagline),
            genre: try container.decodeIfPresent(String.self, forKey: .genre),
            accentHex: try container.decodeIfPresent(String.self, forKey: .accentHex),
            featured: try container.decodeIfPresent(Bool.self, forKey: .featured) ?? false,
            order: try container.decodeIfPresent(Int.self, forKey: .order) ?? 999,
            iconURL: try container.decodeIfPresent(URL.self, forKey: .iconURL),
            solidURL: try container.decodeIfPresent(URL.self, forKey: .solidURL),
            turnURL: try container.decodeIfPresent(URL.self, forKey: .turnURL),
            screenshotURLs: try container.decodeIfPresent([URL].self, forKey: .screenshotURLs) ?? [],
            rating: try container.decodeIfPresent(Double.self, forKey: .rating),
            ratingCount: try container.decodeIfPresent(Int.self, forKey: .ratingCount),
            formattedPrice: try container.decodeIfPresent(String.self, forKey: .formattedPrice),
            platforms: try container.decodeIfPresent([MidgarPlatform].self, forKey: .platforms) ?? [.ios],
            topics: try container.decodeIfPresent([String].self, forKey: .topics) ?? [],
            related: try container.decodeIfPresent([String].self, forKey: .related) ?? [],
            family: try container.decodeIfPresent(String.self, forKey: .family),
            value: try container.decodeIfPresent(Double.self, forKey: .value) ?? 0.5,
            scheme: try container.decodeIfPresent(String.self, forKey: .scheme),
            slot: try container.decodeIfPresent(String.self, forKey: .slot),
            slug: try container.decodeIfPresent(String.self, forKey: .slug),
            moments: try container.decodeIfPresent([String: String].self, forKey: .moments) ?? [:]
        )
    }
}
