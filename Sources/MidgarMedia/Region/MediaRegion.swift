/// The part of a picture that may change, as it was painted: strokes and whole ninths of it, in shares of its sides so it
/// means the same at any size.
public struct MediaRegion: Sendable, Equatable {
    public struct Stroke: Sendable, Equatable {
        public var points: [MediaPoint]
        /// How thick it is, in shares of the longer side.
        public var width: Double
        public var erases: Bool

        public init(points: [MediaPoint], width: Double, erases: Bool) {
            self.points = points
            self.width = width
            self.erases = erases
        }
    }

    /// One thing that was done, which is what undoing takes back.
    public enum Mark: Sendable, Equatable {
        case stroke(Stroke)
        /// A ninth of the picture, counted from the top left, for somebody who cannot draw a line on it.
        case cell(Int, isOn: Bool)
        case everything(isOn: Bool)
    }

    public private(set) var marks: [Mark] = []

    public init() {}

    public mutating func add(_ mark: Mark) { marks.append(mark) }

    @discardableResult
    public mutating func undo() -> Bool { marks.popLast() != nil }

    /// Whether nothing of the picture may change, as far as that can be told without drawing it.
    public var isEmpty: Bool {
        for mark in marks.reversed() {
            switch mark {
            case .stroke(let stroke) where !stroke.erases: return false
            case .cell(_, isOn: true), .everything(isOn: true): return false
            case .everything(isOn: false): return true
            case .stroke, .cell: continue
            }
        }
        return true
    }

    /// Whether the ninth was the last thing said about itself turned on.
    public func hasCell(_ index: Int) -> Bool {
        for mark in marks.reversed() {
            switch mark {
            case .cell(index, let isOn): return isOn
            case .everything(let isOn): return isOn
            case .stroke, .cell: continue
            }
        }
        return false
    }

    /// Where a ninth is, in shares of the picture's sides.
    public static func cell(_ index: Int) -> MediaRect {
        MediaRect(x: Double(index % 3) / 3, y: Double(index / 3) / 3, width: 1.0 / 3, height: 1.0 / 3)
    }
}
