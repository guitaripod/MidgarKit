import Foundation

/// The signed payload one app reads: every live campaign, what its owners may lend, the prices they get in other apps, and the discounts of its own code he switched off. A campaign this version cannot read at all is left out, so one bad entry never hides the others.
struct MidgarOffersDocument: Sendable, Equatable, Decodable {
    let app: String
    let version: Int
    let campaigns: [MidgarCampaign]
    let passes: MidgarPassTerms?
    let elsewhere: [MidgarElsewhere]
    let off: Set<String>

    private enum CodingKeys: String, CodingKey {
        case app, version, campaigns, passes, elsewhere, off
    }

    /// Holds one element, or nothing when it did not decode.
    private struct Lenient<Value: Decodable>: Decodable {
        let value: Value?

        init(from decoder: any Decoder) throws {
            value = try? Value(from: decoder)
        }
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        app = try container.decode(String.self, forKey: .app)
        version = try container.decode(Int.self, forKey: .version)
        campaigns = (try container.decodeIfPresent([Lenient<MidgarCampaign>].self, forKey: .campaigns) ?? []).compactMap(\.value)
        passes = try container.decodeIfPresent(Lenient<MidgarPassTerms>.self, forKey: .passes)?.value
        elsewhere = (try container.decodeIfPresent([Lenient<MidgarElsewhere>].self, forKey: .elsewhere) ?? []).compactMap(\.value)
        off = Set(try container.decodeIfPresent([String].self, forKey: .off) ?? [])
    }
}

/// What the owners of an app may pass on to friends, while he has it switched on.
public struct MidgarPassTerms: Sendable, Equatable, Decodable {
    /// How long a friend's pass opens the app.
    public let days: Int
    /// How many passes one purchase carries.
    public let count: Int
    /// The registry slugs of the apps a reward may be.
    public let rewards: [String]
    /// The days a friend's purchase has to stand before the reward is ready.
    public let hold: Int
}
