import CoreGraphics

/// What somebody looks at on a page, so that the page can go back to it once everything on it got another size, as it does when a phone is turned, a window is pulled wider or the letters grow.
struct BoardSpot<Row> {
    let row: Row
    /// How much of the row is above the edge of what can be seen, from none to all of it.
    private let hidden: CGFloat
    /// How far below that edge the row begins.
    private let below: CGFloat

    /// Finds the first row that can be seen; nil when the page ends above the edge.
    /// - Parameters:
    ///   - rows: What is on the page from top to bottom, each with its place.
    ///   - edge: Where what can be seen begins.
    init?(in rows: some Sequence<(row: Row, frame: CGRect)>, edge: CGFloat) {
        guard let first = rows.first(where: { $0.frame.maxY > edge }) else {
            return nil
        }
        row = first.row
        hidden = max(0, edge - first.frame.minY) / max(1, first.frame.height)
        below = max(0, first.frame.minY - edge)
    }

    /// Where the edge belongs now that the row lies here.
    func edge(at frame: CGRect) -> CGFloat {
        frame.minY + frame.height * hidden - below
    }
}
