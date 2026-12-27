import CoreGraphics

/// One tile of a shelf: something that was made, or something on its way.
public struct MediaShelfItem: Hashable, Sendable, Identifiable {
    public enum State: Hashable, Sendable {
        case waiting
        /// How far it is, or nil while nobody can say.
        case working(Double?)
        case done
        case failed
        case stopped
    }

    public let id: String
    public var state: State
    /// The words it was asked for with, which is what it is called for somebody who hears it.
    public var words: String
    /// A clip rather than a picture.
    public var isClip: Bool

    public init(id: String, state: State, words: String, isClip: Bool = false) {
        self.id = id
        self.state = state
        self.words = words
        self.isClip = isClip
    }

    public var isOut: Bool {
        switch state {
        case .waiting, .working: true
        case .done, .failed, .stopped: false
        }
    }
}
