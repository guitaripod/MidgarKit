/// The part of a screen a stage has, and how far a picture on it may go under what floats there.
///
/// The stage is the whole screen and everything else lies on it. A picture that can fill the width does, from
/// edge to edge and under the bars. One that cannot stands whole in what the bars leave, as a card.
public struct MediaOpening: Sendable, Equatable {
    /// What no bar, button or tile covers.
    public var clear: MediaRect
    /// As far as a picture may go under what floats over its edges.
    public var reach: MediaRect
    /// How much of a picture's height may lie behind what stands at the foot, 0...1. More while somebody
    /// writes, so a picture stays where it is when the keyboard comes up under it.
    public var hidden: Double
    /// Nothing stands at the foot, so a picture may have all the height there is.
    public var isTall: Bool

    public init(
        clear: MediaRect = .zero, reach: MediaRect = .zero, hidden: Double = 0, isTall: Bool = false
    ) {
        self.clear = clear
        self.reach = reach
        self.hidden = hidden
        self.isTall = isTall
    }

    /// Where a picture stands.
    public struct Place: Sendable, Equatable {
        public var rect: MediaRect
        /// It ends inside the screen on both sides, and has corners to round.
        public var isCard: Bool

        public init(rect: MediaRect = .zero, isCard: Bool = false) {
            self.rect = rect
            self.isCard = isCard
        }
    }

    /// The room between a card and the sides of what it stands in.
    public static let margin = 16.0
    /// The room a portal's edge needs around it for its light.
    public static let rim = 22.0

    /// What is left of the clear part over this much height of words at its foot.
    public func calm(over words: Double) -> MediaRect {
        MediaRect(x: clear.x, y: clear.y, width: clear.width, height: max(0, clear.height - words))
    }

    /// Where a picture of this shape, its height over its width, ends up over `words`.
    public func picture(ratio: Double, over words: Double = 0) -> Place {
        let shape = ratio > 0 ? ratio : 1
        let calm = calm(over: words)
        let tall = reach.width * shape
        if reach.width > 0, tall * (1 - min(max(hidden, 0), 1)) <= reach.height {
            let lowest = max(reach.y, reach.maxY - tall)
            let y = min(max(calm.midY - tall / 2, reach.y), lowest)
            return Place(rect: MediaRect(x: reach.x, y: y, width: reach.width, height: tall), isCard: false)
        }
        if isTall { return Place(rect: reach.fitting(ratio: shape), isCard: false) }
        return Place(rect: Self.inset(calm, across: Self.margin, down: 0).fitting(ratio: shape), isCard: true)
    }

    /// Where a picture of this shape is painted, with room around it for the light of the opening's edge.
    public func frame(ratio: Double, over words: Double = 0) -> MediaRect {
        Self.inset(calm(over: words), across: Self.rim, down: Self.rim / 2).fitting(ratio: ratio > 0 ? ratio : 1)
    }

    private static func inset(_ rect: MediaRect, across: Double, down: Double) -> MediaRect {
        MediaRect(
            x: rect.x + across, y: rect.y + down, width: max(0, rect.width - 2 * across),
            height: max(0, rect.height - 2 * down))
    }
}
