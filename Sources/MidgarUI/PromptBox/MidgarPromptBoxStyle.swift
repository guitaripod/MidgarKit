#if canImport(UIKit) && os(iOS)
import UIKit

/// How a prompt box looks in its app: the colours it takes over and how large its parts are.
@MainActor
public struct MidgarPromptBoxStyle {
    /// What was typed.
    public var ink: UIColor
    /// What the empty box says, and the plus.
    public var quiet: UIColor
    /// The caret and the button that acts.
    public var accent: UIColor
    /// What is drawn on the button.
    public var onAccent: UIColor
    /// The spark on a button that does more when it is held.
    public var spark: UIColor
    public var metrics: Metrics

    public init(ink: UIColor, quiet: UIColor, accent: UIColor, onAccent: UIColor, spark: UIColor, metrics: Metrics = .touch) {
        self.ink = ink
        self.quiet = quiet
        self.accent = accent
        self.onAccent = onAccent
        self.spark = spark
        self.metrics = metrics
    }

    public struct Metrics: Sendable, Equatable {
        /// The least the box is tall, holding one line. Its corners are half of it.
        public var least: CGFloat
        /// How wide the round button is.
        public var button: CGFloat
        /// How large the button's symbol is.
        public var glyph: CGFloat

        public init(least: CGFloat, button: CGFloat, glyph: CGFloat) {
            self.least = least
            self.button = button
            self.glyph = glyph
        }

        /// For a finger.
        public static let touch = Metrics(least: 52, button: 34, glyph: 15)
        /// For a pointer.
        public static let pointer = Metrics(least: 44, button: 30, glyph: 14)

        /// How far the button stands from the edges, which puts it on the centre of the box's corner.
        var inset: CGFloat { (least - button) / 2 }
    }
}

/// What the button of a prompt box does when it is pressed: its symbol is the verb.
public struct MidgarPromptFace: Equatable, Sendable {
    public var symbol: String
    public var label: String
    public var hint: String?
    /// What holding the button does, in the words VoiceOver offers it with. The button wears a spark for it.
    public var held: String?
    /// Whether a press does anything.
    public var acts: Bool

    public init(symbol: String = "arrow.up", label: String, hint: String? = nil, held: String? = nil, acts: Bool = true) {
        self.symbol = symbol
        self.label = label
        self.hint = hint
        self.held = held
        self.acts = acts
    }
}
#endif
