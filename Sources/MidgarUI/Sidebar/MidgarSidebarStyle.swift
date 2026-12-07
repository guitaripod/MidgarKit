#if canImport(UIKit) && os(iOS)
import UIKit

/// Everything that decides how a Midgar sidebar looks, moves and feels, in one place. The views read it and hold no
/// number or colour of their own, and no app can set it: an app's only say in the look is its `MidgarTheme` (accent,
/// colours, type design), which this reads. A change here is a change to every app's sidebar.
@available(iOS 17.0, *)
@MainActor
enum MidgarSidebarStyle {
    /// The gap between the panel and the edges of the screen it floats inside.
    static let gap: CGFloat = 8
    /// The panel's width on an upright phone, before whatever the screen's own edge takes from it on its side.
    static let widest: CGFloat = 340
    /// How much of the screen stays beside the panel, to see where one is and to tap to go back there.
    static let beside: CGFloat = 56
    /// How far past the edge the panel rests when shut, so its shadow is out of sight too.
    static let hidingRoom: CGFloat = 32
    static let deepestShade: CGFloat = 0.42
    static let panelRadius: CGFloat = 30
    static let fallbackShadow = (opacity: Float(0.3), radius: CGFloat(24), offset: CGSize(width: 0, height: 8))

    static let openDuration: TimeInterval = 0.46
    static let openBounce: CGFloat = 0.2
    static let closeDuration: TimeInterval = 0.36
    /// How hard the panel lands when it was set down, and how much harder a throw makes it, reached at `thudFullSpeed`.
    static let thudBase: CGFloat = 0.55
    static let thudExtra: CGFloat = 0.45
    static let thudFullSpeed: CGFloat = 2400

    /// How long a screen rests before the first look, and between tries while something is in the way.
    static let peekPause: TimeInterval = 1.4
    static let peekTries = 20
    /// How much of the panel's width the first look shows.
    static let peekShare: CGFloat = 0.36
    static let peekOut: TimeInterval = 0.55
    static let peekBounce: CGFloat = 0.28
    static let peekStay: TimeInterval = 0.7

    static let listTopInset: CGFloat = 4
    /// How far a row fades as it passes under the head or past the panel's foot, instead of being cut.
    static let edgeFade: CGFloat = 24
    /// From iOS 26 the system runs a sidebar row's highlight to the list's own trailing edge, counting on a margin
    /// outside the list that this panel does not have.
    static let rowHighlightTrailingInset: CGFloat = 12
    /// A row's picture, an app's icon at the size the system's sidebar draws a row's symbol, rounded as one.
    static let rowArtSide: CGFloat = 24
    static let rowArtRadius: CGFloat = rowArtSide * 0.225
    static let headerTop: CGFloat = 8
    static let headerPadding = UIEdgeInsets(top: 12, left: 20, bottom: 12, right: 20)
    static let headerSpacing: CGFloat = 12
    static let avatarDiameter: CGFloat = 44
    static let onAvatar = UIColor.white
    static let pressedAlpha: CGFloat = 0.55
    static let footerMarkSide: CGFloat = 22

    static let cardRadius: CGFloat = 18
    static let cardInset: CGFloat = 12
    /// The room above and below a card's well, so two cards, or a card and a row's highlight, never touch.
    static let cardGap: CGFloat = 3
    static let cardFill: CGFloat = 0.07
    static let cardFillPressed: CGFloat = 0.14
    /// The card's fill with Increase Contrast on, so its well still shows against glass.
    static let cardFillContrasted: CGFloat = 0.14
    static let cardFillContrastedPressed: CGFloat = 0.24
    static let cardSpacing: CGFloat = 12
    static let cardLineSpacing: CGFloat = 2
    static let cardColumnSpacing: CGFloat = 8
    static let stillSize = CGSize(width: 104, height: 58.5)
    static let stillRadius: CGFloat = 10
    static let stillPlaceholder: CGFloat = 0.08
    static let progressHeight: CGFloat = 3
    static let progressTrack = UIColor.black.withAlphaComponent(0.45)
    static let tileSide: CGFloat = 44
    static let tileRadius: CGFloat = 12
    static let tileFill = 0.16
    static let tileSymbol = UIImage.SymbolConfiguration(pointSize: 19, weight: .semibold)
    static let ringSide: CGFloat = 16
    static let dotSide: CGFloat = 10
    /// The health dot and its ring when the dot carries a glyph, for people who do not tell its colours apart.
    static let markedRingSide: CGFloat = 20
    static let markedDotSide: CGFloat = 15
    static let dotInset: CGFloat = 3
    /// Room kept between a locked card's text and the lock at its corner.
    static let lockGap: CGFloat = 6
    static let capsulePadding = UIEdgeInsets(top: 6, left: 14, bottom: 6, right: 14)

    static var theme: MidgarTheme { MidgarTheme.current }
    static var accent: UIColor { theme.uiAccent }
    static var label: UIColor { theme.uiLabel }
    static var secondaryLabel: UIColor { theme.uiSecondaryLabel }
    static var tertiaryLabel: UIColor { .tertiaryLabel }
    static var surface: UIColor { theme.uiSurface }
    static var destructive: UIColor { theme.uiDestructive }
    static var good: UIColor { theme.uiSuccess }
    static var tileBackground: UIColor { theme.accent.opacity(tileFill).uiColor }
    static var onAccent: UIColor { readable(on: theme.accent).uiColor }

    /// The card's well: a wash of the label colour, deeper while pressed and with Increase Contrast on.
    static func cardBackground(pressed: Bool) -> UIColor {
        let label = label
        return UIColor { traits in
            let contrasted = traits.accessibilityContrast == .high
            let fill = switch (pressed, contrasted) {
            case (false, false): cardFill
            case (true, false): cardFillPressed
            case (false, true): cardFillContrasted
            case (true, true): cardFillContrastedPressed
            }
            return label.resolvedColor(with: traits).withAlphaComponent(fill)
        }
    }

    /// The initials' gradient on the avatar: the accent, from a deep shade of it at the top to itself.
    static var avatarGradient: [UIColor] {
        [theme.accent.shaded(0.45).uiColor, theme.accent.uiColor]
    }

    static var name: UIFont { font(.headline, 17, .semibold) }
    static var subtitle: UIFont { font(.footnote, 13, .regular) }
    static var initials: UIFont { font(.headline, 17, .bold) }
    static var leadAction: UIFont { font(.caption1, 12, .semibold) }
    static var leadActionMark: UIFont { font(.caption2, 11, .bold) }
    static var cardTitle: UIFont { font(.subheadline, 15, .semibold) }
    static var cardDetail: UIFont { font(.caption1, 12, .regular) }
    static var capsule: UIFont { font(.footnote, 13, .semibold) }
    static var footer: UIFont { font(.footnote, 13, .regular) }
    static var chevron: UIFont { font(.footnote, 13, .semibold) }
    static var lock: UIFont { font(.caption1, 12, .semibold) }
    static var healthMark: UIImage.SymbolConfiguration { UIImage.SymbolConfiguration(pointSize: 8, weight: .heavy) }

    /// A font of `size` points at the default text size that follows Dynamic Type as `style` does, in the theme's design.
    static func font(_ style: UIFont.TextStyle, _ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        let descriptor = base.fontDescriptor.withDesign(theme.fontDesign.descriptorDesign) ?? base.fontDescriptor
        return UIFontMetrics(forTextStyle: style).scaledFont(for: UIFont(descriptor: descriptor, size: size))
    }

    /// Black or white, whichever reads better on `color` in each appearance.
    private static func readable(on color: MidgarColor) -> MidgarColor {
        func pick(_ value: MidgarColor.RGBA) -> MidgarColor.RGBA {
            let luminance = 0.2126 * value.red + 0.7152 * value.green + 0.0722 * value.blue
            return luminance > 0.6 ? MidgarColor.RGBA(hex: 0x000000) : MidgarColor.RGBA(hex: 0xFFFFFF)
        }
        return MidgarColor(light: pick(color.light), dark: pick(color.dark))
    }
}

@available(iOS 17.0, *)
extension MidgarColor {
    /// This colour mixed toward black by `amount`, from 0 (unchanged) to 1 (black).
    func shaded(_ amount: Double) -> MidgarColor {
        func shade(_ value: RGBA) -> RGBA {
            RGBA(red: value.red * (1 - amount), green: value.green * (1 - amount), blue: value.blue * (1 - amount), alpha: value.alpha)
        }
        return MidgarColor(light: shade(light), dark: shade(dark))
    }
}
#endif
