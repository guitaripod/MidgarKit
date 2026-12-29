import CoreGraphics

/// The two shapes of a prompt box. While its words fit beside its buttons it is one line of everything, a capsule.
/// From the second line the words take the whole width and the buttons stand in a row under them, because a paragraph
/// squeezed between two buttons is a column.
///
/// The words are measured against the narrow line in both shapes, so which one a box is in never depends on the shape
/// it had, but for a little slack on the way back: a word typed and deleted at the edge would otherwise move the whole
/// box twice.
public enum MidgarPromptShape: Sendable, Equatable {
    case line
    case page

    /// How far the words must come back from the end of the line for the box to close on them.
    static let slack: CGFloat = 14
    /// The most characters that could fit on any one line, past which nobody measures them.
    static let mostOnALine = 400

    /// The shape for words that take `width` on one line where the narrow line has `room` for them. `breaks` says that
    /// they hold a line break or are too many for one line.
    func settled(width: CGFloat, room: CGFloat, breaks: Bool) -> MidgarPromptShape {
        if breaks { return .page }
        return width <= (self == .line ? room : room - Self.slack) ? .line : .page
    }

    /// The height the words are given: what they need, held between one line and the most lines the box grows to.
    static func height(natural: CGFloat, oneLine: CGFloat, lineHeight: CGFloat, mostLines: Int) -> CGFloat {
        let most = (lineHeight * CGFloat(max(1, mostLines))).rounded(.up) + 2
        return min(max(oneLine, natural.rounded(.up)), max(oneLine, most))
    }
}
