import CoreGraphics

/// Where the entry card puts its two halves: the miniature honeycomb at the trailing end and the
/// title block at the leading one, so the text starts at the edge its language starts lines at and
/// never runs under the honeycomb. In a right-to-left language the two swap sides, and the light
/// behind the honeycomb goes with it.
struct PortalEntryLayout: Equatable {
    /// How far from the honeycomb's centre the title block has to stay.
    static let honeycombReach: CGFloat = 66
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

    init(width: CGFloat, scale: CGFloat, rightToLeft: Bool) {
        let margin = Self.margin * scale
        let honeycombFromLeading = max(width - 80 * scale, width * 0.64)
        textWidth = max(0, honeycombFromLeading - Self.honeycombReach * scale - margin)
        honeycombCentreX = rightToLeft ? width - honeycombFromLeading : honeycombFromLeading
        textX = rightToLeft ? width - margin - textWidth : margin
        textStartsAtTheRight = rightToLeft
        glowStartX = rightToLeft ? 0.22 : 0.78
        glowEndX = rightToLeft ? -0.25 : 1.25
        backdropStartX = rightToLeft ? 1 : 0
        backdropEndX = rightToLeft ? 0 : 1
    }
}
