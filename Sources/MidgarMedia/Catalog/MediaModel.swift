import Foundation

/// Something that makes pictures or clips, as whoever serves it describes it.
public struct MediaModel: Sendable, Equatable, Identifiable {
    public enum Output: String, Sendable, Codable {
        case picture
        case clip
    }

    public var id: String
    public var name: String
    public var summary: String?
    public var makes: Output
    /// What one of them costs, in whatever the app sells.
    public var price: Int
    /// How many pictures it takes to work from. None is a model that only reads words.
    public var references: Int
    /// It shows what it has while it works.
    public var hasSketches: Bool
    /// About how long one takes, in seconds.
    public var seconds: Double
    public var controls: [MediaControl]

    public init(
        id: String, name: String, summary: String? = nil, makes: Output = .picture, price: Int = 1, references: Int = 0,
        hasSketches: Bool = false, seconds: Double = 20, controls: [MediaControl] = []
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.makes = makes
        self.price = price
        self.references = references
        self.hasSketches = hasSketches
        self.seconds = seconds
        self.controls = controls.filter(\.isUsable)
    }

    public func control(_ id: String) -> MediaControl? { controls.first { $0.id == id } }

    public func control(_ meaning: MediaControl.Meaning) -> MediaControl? { control(meaning.rawValue) }

    /// What can be set now, those worth a place of their own first.
    public func controls(hasReference: Bool) -> (main: [MediaControl], more: [MediaControl]) {
        let open = controls.filter { hasReference || !$0.needsReference }
        return (open.filter(\.isMain), open.filter { !$0.isMain })
    }

    /// Whether a part of a picture can be painted over and only that part changed.
    public var takesRegion: Bool { controls.contains { $0.kind == .region } }
}

extension MediaModel: Codable {
    private enum Key: String, CodingKey {
        case id, name, summary, makes, price, references, hasSketches = "sketches", seconds, controls
    }

    /// A control of a kind this version does not know is left out rather than refusing the model that has it.
    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        self.init(
            id: try box.decode(String.self, forKey: .id), name: try box.decode(String.self, forKey: .name),
            summary: try box.decodeIfPresent(String.self, forKey: .summary),
            makes: try box.decodeIfPresent(Output.self, forKey: .makes) ?? .picture,
            price: try box.decodeIfPresent(Int.self, forKey: .price) ?? 1,
            references: try box.decodeIfPresent(Int.self, forKey: .references) ?? 0,
            hasSketches: try box.decodeIfPresent(Bool.self, forKey: .hasSketches) ?? false,
            seconds: try box.decodeIfPresent(Double.self, forKey: .seconds) ?? 20,
            controls: try box.decodeIfPresent(MediaLossy<MediaControl>.self, forKey: .controls)?.kept ?? [])
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.container(keyedBy: Key.self)
        try box.encode(id, forKey: .id)
        try box.encode(name, forKey: .name)
        try box.encodeIfPresent(summary, forKey: .summary)
        try box.encode(makes, forKey: .makes)
        try box.encode(price, forKey: .price)
        try box.encode(references, forKey: .references)
        try box.encode(hasSketches, forKey: .hasSketches)
        try box.encode(seconds, forKey: .seconds)
        try box.encode(controls, forKey: .controls)
    }
}

/// The models an app can ask, in the order it offers them.
public struct MediaCatalog: Sendable, Equatable, Codable {
    public var models: [MediaModel]

    public init(models: [MediaModel]) { self.models = models }

    private enum Key: String, CodingKey { case models }

    public init(from decoder: any Decoder) throws {
        models = try decoder.container(keyedBy: Key.self).decode(MediaLossy<MediaModel>.self, forKey: .models).kept
    }

    public func model(_ id: String) -> MediaModel? { models.first { $0.id == id } }
}

/// A list that keeps what it can read and passes over what it cannot.
private struct MediaLossy<Element: Decodable>: Decodable {
    var kept: [Element] = []

    private struct Anything: Decodable {}

    init(from decoder: any Decoder) throws {
        var list = try decoder.unkeyedContainer()
        while !list.isAtEnd {
            if let element = try? list.decode(Element.self) { kept.append(element) } else { _ = try list.decode(Anything.self) }
        }
    }
}
