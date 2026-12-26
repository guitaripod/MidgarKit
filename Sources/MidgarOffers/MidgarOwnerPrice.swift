import Foundation

/// A lower price in another app, for people who own this one. This app cannot know the amount, which the App Store tells only the app that sells it, so it never names one: it says that the price is there, and the other app shows it.
public struct MidgarOwnerPrice: Sendable, Equatable, Identifiable {
    /// The registry slug of the app that has the price.
    public let app: String
    /// The registry slugs of this person's apps that earn it, in alphabetical order.
    public let because: [String]

    public var id: String { app }
}

/// A campaign of another app as the store of this one hears of it: enough to tell whether it is for the person here, and nothing to sell it with.
struct MidgarElsewhere: Sendable, Equatable {
    let app: String
    let until: String?
    let audience: MidgarCampaign.Audience
    /// False when a newer service asks a question about the person that this version does not know.
    let isUnderstood: Bool
}

extension MidgarElsewhere: Decodable {
    private enum Key: String, CodingKey {
        case app, until, who
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        app = try container.decode(String.self, forKey: .app)
        until = try container.decodeIfPresent(String.self, forKey: .until)
        (audience, isUnderstood) = try MidgarCampaign.Audience.read(from: container, forKey: .who)
    }
}
