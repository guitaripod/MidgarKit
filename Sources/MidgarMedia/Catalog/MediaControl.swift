import Foundation

/// One of the answers a control takes.
public struct MediaOption: Sendable, Equatable, Codable {
    public var value: MediaValue
    /// What it is called, for a value this version of the kit has no word of its own for.
    public var label: String?
    /// How many times the model's price it costs. Nothing said is one.
    public var price: Double?
    /// Height over width of what comes out, for a shape.
    public var ratio: Double?
    /// What other controls may still be while this is chosen: a transparent ground cannot be a JPEG.
    public var narrows: [String: [MediaValue]]?

    public init(
        _ value: MediaValue, label: String? = nil, price: Double? = nil, ratio: Double? = nil,
        narrows: [String: [MediaValue]]? = nil
    ) {
        self.value = value
        self.label = label
        self.price = price
        self.ratio = ratio
        self.narrows = narrows
    }
}

/// Something a model can be told besides the words. A model declares the ones it has, and an interface draws those and
/// no others.
public struct MediaControl: Sendable, Equatable, Identifiable {
    public enum Kind: String, Sendable, Codable {
        /// One of a few.
        case choice
        /// On or off.
        case toggle
        /// Anywhere between two numbers.
        case range
        /// The part of a picture that may change, painted by hand.
        case region
    }

    /// Which of the meanings the kit knows it has. Anything else is drawn from its `kind` and its own label.
    public enum Meaning: String, Sendable, CaseIterable {
        case shape
        case resolution
        case quality
        case count
        case background
        case format
        case compression
        case thinking
        case detail
        case likeness
        case strictness
        case region
    }

    public var id: String
    public var kind: Kind
    /// The name of the field a request carries it in.
    public var wire: String
    public var label: String?
    public var options: [MediaOption]
    /// The ends of a range and how far apart its stops are.
    public var least: Double
    public var most: Double
    public var stride: Double
    public var standard: MediaValue
    /// Worth a place before anybody asks for more.
    public var isMain: Bool
    /// Only means something once a picture is attached.
    public var needsReference: Bool

    public init(
        _ id: String, kind: Kind = .choice, wire: String? = nil, label: String? = nil, options: [MediaOption] = [],
        least: Double = 0, most: Double = 1, stride: Double = 0, standard: MediaValue, isMain: Bool = false,
        needsReference: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.wire = wire ?? id
        self.label = label
        self.options = options
        self.least = least
        self.most = most
        self.stride = stride
        self.standard = standard
        self.isMain = isMain
        self.needsReference = needsReference
    }

    public var meaning: Meaning? { Meaning(rawValue: id) }

    public func option(_ value: MediaValue) -> MediaOption? { options.first { $0.value == value } }

    /// Whether one answer costs more than another, which whoever chooses has to see.
    public var hasPrices: Bool { Set(options.map { $0.price ?? 1 }).count > 1 }

    /// Whether this can be drawn and answered at all: a choice of one is no choice.
    var isUsable: Bool {
        switch kind {
        case .choice: options.count > 1 && option(standard) != nil
        case .toggle: standard.flag != nil
        case .range: least < most && (standard.number.map { (least...most).contains($0) } ?? false)
        case .region: true
        }
    }

    /// The nearest thing to `value` this control takes, or nil when it takes nothing like it.
    func accepts(_ value: MediaValue) -> MediaValue? {
        switch kind {
        case .choice: option(value)?.value
        case .toggle: value.flag.map(MediaValue.flag)
        case .range:
            value.number.map { number in
                let kept = min(max(number, least), most)
                guard stride > 0 else { return .number(kept) }
                return .number(min(most, least + ((kept - least) / stride).rounded() * stride))
            }
        case .region: nil
        }
    }
}

extension MediaControl: Codable {
    private enum Key: String, CodingKey {
        case id, kind, wire, label, options, least, most, stride, standard, isMain = "main", needsReference = "needs_reference"
    }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        let id = try box.decode(String.self, forKey: .id)
        self.init(
            id, kind: try box.decode(Kind.self, forKey: .kind), wire: try box.decodeIfPresent(String.self, forKey: .wire),
            label: try box.decodeIfPresent(String.self, forKey: .label),
            options: try box.decodeIfPresent([MediaOption].self, forKey: .options) ?? [],
            least: try box.decodeIfPresent(Double.self, forKey: .least) ?? 0,
            most: try box.decodeIfPresent(Double.self, forKey: .most) ?? 1,
            stride: try box.decodeIfPresent(Double.self, forKey: .stride) ?? 0,
            standard: try box.decodeIfPresent(MediaValue.self, forKey: .standard) ?? .flag(false),
            isMain: try box.decodeIfPresent(Bool.self, forKey: .isMain) ?? false,
            needsReference: try box.decodeIfPresent(Bool.self, forKey: .needsReference) ?? false)
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.container(keyedBy: Key.self)
        try box.encode(id, forKey: .id)
        try box.encode(kind, forKey: .kind)
        try box.encode(wire, forKey: .wire)
        try box.encodeIfPresent(label, forKey: .label)
        if !options.isEmpty { try box.encode(options, forKey: .options) }
        if kind == .range {
            try box.encode(least, forKey: .least)
            try box.encode(most, forKey: .most)
            try box.encode(stride, forKey: .stride)
        }
        try box.encode(standard, forKey: .standard)
        if isMain { try box.encode(true, forKey: .isMain) }
        if needsReference { try box.encode(true, forKey: .needsReference) }
    }
}
