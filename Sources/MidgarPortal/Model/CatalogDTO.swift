import Foundation

struct CatalogResponse: Codable {
    let version: Int
    let updatedAt: String?
    let developer: CatalogDeveloper?
    let apps: [CatalogEntry]
}

struct CatalogDeveloper: Codable {
    let name: String?
    let artistId: String?
}

struct CatalogEntry: Codable {
    let appId: String
    let bundleId: String
    let name: String
    let called: String?
    let tagline: String?
    let genre: String?
    let accent: String?
    let featured: Bool?
    let order: Int?
    let icon: URL?
    /// Where the picture of the app's solid model and the sheet it turns on are served. An app that has no model yet has neither.
    let solid: URL?
    let turn: URL?
    let screenshots: [URL]?
    let platforms: [MidgarPlatform]?
    let topics: [String]?
    let related: [String]?
    let slug: String?
    let moments: [String: String]?
    let family: String?
    let value: Double?
    let status: String?
    let scheme: String?
    let slot: String?
    /// The product's App Store stars over every country, as its page on midgarcorp.cc shows them.
    let rating: Double?
    let ratingCount: Int?

    /// Staged entries are listed in the catalog ahead of their release and only appear once the
    /// App Store itself starts returning them.
    var isStaged: Bool { status?.lowercased() == "staged" }
}
