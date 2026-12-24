import CoreGraphics

/// Where the entry card puts its two halves: the miniature honeycomb at the trailing end and the
/// title block at the leading one, so the text starts at the edge its language starts lines at and
/// never runs under the honeycomb. A title that needs more room than that leaves it pushes the
/// honeycomb towards the trailing edge, which cuts its outer apps before a word is made smaller.
/// In a right-to-left language the two swap sides, and the light behind the honeycomb goes with it.
struct PortalEntryLayout: Equatable {
    /// How far from the honeycomb's centre the title block has to stay: its outermost app ends 78
    /// points from there.
    static let honeycombReach: CGFloat = 84
    /// How close to the card's trailing edge the honeycomb's centre may be pushed, which leaves the
    /// host's own app whole.
    static let honeycombFromEdge: CGFloat = 48
    static let margin: CGFloat = 20

    let honeycombCentreX: CGFloat
    let textX: CGFloat
    let textWidth: CGFloat
    /// Whether the text hugs the right end of its block, the edge away from the honeycomb.
    let textStartsAtTheRight: Bool
    /// The ends of the glow and of the backdrop's slope along the card, in the layer's unit space.
    let glowStartX: CGFloat
    let glowEndX: CGFloat
    let backdropStartX: CGFloat
    let backdropEndX: CGFloat

    /// `titleWidth` is what the title takes on one line at its full size.
    init(width: CGFloat, scale: CGFloat, rightToLeft: Bool, titleWidth: CGFloat) {
        let margin = Self.margin * scale
        let reach = Self.honeycombReach * scale
        let atRest = max(width - 80 * scale, width * 0.64)
        let pushed = min(margin + titleWidth.rounded(.up) + reach, width - Self.honeycombFromEdge * scale)
        let honeycombFromLeading = max(atRest, pushed)
        textWidth = max(0, honeycombFromLeading - reach - margin)
        honeycombCentreX = rightToLeft ? width - honeycombFromLeading : honeycombFromLeading
        textX = rightToLeft ? width - margin - textWidth : margin
        textStartsAtTheRight = rightToLeft
        glowStartX = rightToLeft ? 0.22 : 0.78
        glowEndX = rightToLeft ? -0.25 : 1.25
        backdropStartX = rightToLeft ? 1 : 0
        backdropEndX = rightToLeft ? 0 : 1
    }
}
