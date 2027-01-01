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
    /// A row of media's picture, beside its two lines: as tall as the two lines, and at most this wide for a still.
    static let mediaArtHeight: CGFloat = 40
    static let mediaArtWidest: CGFloat = 56
    /// A symbol on a tile of its tint, as Settings marks its places, and the glyph on it.
    static let symbolTileSide: CGFloat = 28
    static let symbolTileGlyph: CGFloat = 15
    /// A picture that has not arrived: the symbol on a faint tile in the picture's shape.
    static let placeholderGlyphShare: CGFloat = 0.42
    /// A shelf: how many of each shape stand across it, the gap between them and under a picture.
    static let shelfSpacing: CGFloat = 10
    static let shelfCaptionGap: CGFloat = 6
    static let shelfInset = NSDirectionalEdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0)
    /// The disc at a shelf picture's corner that carries its live mark or lock, dark over any picture.
    static let shelfMarkSide: CGFloat = 22
    static let shelfMarkInset: CGFloat = 5
    static let shelfMarkDisc = UIColor.black.withAlphaComponent(0.55)
    static let shelfMark = UIImage.SymbolConfiguration(pointSize: 10, weight: .bold)
    /// The room above and below a row of media, so two pictures on top of each other never touch.
    static let mediaRowPadding: CGFloat = 5
    static let headerTop: CGFloat = 8
    static let headerPadding = UIEdgeInsets(top: 12, left: 20, bottom: 12, right: 20)
    static let headerSpacing: CGFloat = 12
    static let avatarDiameter: CGFloat = 44
    static let onAvatar = UIColor.white
    /// The app's icon as a solid thing in the avatar's place: a little larger, since nothing cuts it round, and grown with
    /// the text only as far as it stays sharp.
    static let iconSide: CGFloat = 54
    static let iconLargestSide: CGFloat = 66
    /// How far past the icon a finger still takes hold of it.
    static let iconReach: CGFloat = 8
    static let iconPressed: CGFloat = 0.94
    static let iconTurn: TimeInterval = 1.2
    static let iconSettle: TimeInterval = 0.7
    /// How much longer than `iconSettle` the hardest throw spins on.
    static let iconSpinsOn: TimeInterval = 1.3
    /// The most half turns a second it is thrown at. Faster, a 60 Hz screen would show it turning backwards.
    static let iconFastest = 24.0
    static let iconWelcomeEvery = Duration.seconds(60)
    static let iconSheetStays = Duration.seconds(5)
    static let pressedAlpha: CGFloat = 0.55
    static let footerMarkSide: CGFloat = 22
    /// How far the standing card at the panel's foot keeps from the panel's edges, and from the list above it.
    static let footMargin: CGFloat = 12
    static let footGap: CGFloat = 6

    static let cardRadius: CGFloat = 18
    static let cardInset: CGFloat = 12
    /// How dark the canopy is under the head's words at rest, and once it has folded into the bar behind them.
    static let canopyShade: CGFloat = 0.5
    static let canopyShadeFolded: CGFloat = 0.72
    /// What stands behind a window's glass until its view does.
    static let windowGround = UIColor(red: 0.10, green: 0.10, blue: 0.20, alpha: 1)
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
    static let ringTileSide: CGFloat = 60
    static let ringTileRadius: CGFloat = 16
    /// The dark a ring of light turns on, the same in either appearance.
    static let ringGround = UIColor(red: 0.035, green: 0.035, blue: 0.055, alpha: 1)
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

    static let premiumStageHeight: CGFloat = 168
    /// The band at the top of the stage that the tier's name stands in: the hero's cards hang below it and only its light
    /// reaches up behind the name, so no card ever covers it.
    static let premiumNameBand: CGFloat = 36
    static let premiumPadding: CGFloat = 14
    /// How far below the tier's last line the crown's ground fades into the glass.
    static let premiumCrownFade: CGFloat = 52
    /// The strip at the panel's floor an owned tier's light rises from, and how far above it the light fades away.
    static let floorHeight: CGFloat = 132
    static let floorRise: CGFloat = 190
    static let premiumActionGap: CGFloat = 14
    static let premiumActionHeight: CGFloat = 44
    static let premiumActionPadding: CGFloat = 11
    static let premiumPressedAlpha: CGFloat = 0.8
    static let premiumNameKern: CGFloat = 1.4
    /// How far the stage's light reaches below the stage, over the headline, before it has faded away.
    static let premiumBleed = UIEdgeInsets(top: premiumNameBand, left: 0, bottom: 64, right: 0)
    static let premiumWelcomeEvery = Duration.seconds(60)
    static let premiumGround = UIColor(white: 0.06, alpha: 1)
    static let premiumNameColor = UIColor.white.withAlphaComponent(0.92)
    static let premiumCaptionFade: TimeInterval = 0.18

    /// The tour's line in the tint brightened toward white, so even a deep tint reads on the dark card.
    static func premiumCaptionColor(_ tint: MidgarColor?) -> UIColor {
        let base = (tint ?? theme.accent).uiColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        base.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let lift: CGFloat = 0.45
        return UIColor(red: red + (1 - red) * lift, green: green + (1 - green) * lift, blue: blue + (1 - blue) * lift, alpha: 1)
    }
    static let premiumBody = UIColor.white.withAlphaComponent(0.74)
    static let premiumDetail = UIColor.white.withAlphaComponent(0.55)

    /// The crown's ground: a deep shade of the tint behind the head, and the stage's black the hero lights below it.
    static func crownGround(_ tint: MidgarColor?) -> (deep: UIColor, ground: UIColor) {
        let deep = (tint ?? theme.accent).shaded(0.58).uiColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        return (deep, premiumGround)
    }

    static var theme: MidgarTheme { MidgarTheme.current }
    static var accent: UIColor { theme.uiAccent }
    static var label: UIColor { theme.uiLabel }
    static var secondaryLabel: UIColor { theme.uiSecondaryLabel }
    static var tertiaryLabel: UIColor { .tertiaryLabel }
    /// The third line of a card, a step back from its second and still read at arm's length on glass.
    static var tallyLabel: UIColor { theme.secondaryLabel.opacity(0.8).uiColor }
    static var surface: UIColor { theme.uiSurface }
    static var destructive: UIColor { theme.uiDestructive }
    static var good: UIColor { theme.uiSuccess }
    static var tileBackground: UIColor { theme.accent.opacity(tileFill).uiColor }

    /// The tile's wash in `tint`, or in the accent.
    static func tileBackground(_ tint: MidgarColor?) -> UIColor {
        (tint ?? theme.accent).opacity(tileFill).uiColor
    }

    /// `tint` as a colour, or the accent.
    static func tinted(_ tint: MidgarColor?) -> UIColor {
        tint?.uiColor ?? accent
    }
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

    /// The corner of a picture of `shape` that is `side` points across at its narrowest.
    static func artRadius(_ shape: MidgarSidebarArt.Shape, side: CGFloat) -> CGFloat {
        switch shape {
        case .icon: side * 0.225
        case .cover: max(3, side * 0.1)
        case .circle: side / 2
        case .poster, .wide: max(3, side * 0.08)
        }
    }

    /// A picture of `shape` as large as fits a place `height` tall and at most `widest` across.
    static func artSize(_ shape: MidgarSidebarArt.Shape, height: CGFloat, widest: CGFloat) -> CGSize {
        let aspect = CGFloat(shape.aspect)
        let width = min(height * aspect, widest)
        return CGSize(width: width.rounded(), height: (width / aspect).rounded())
    }

    /// How many pictures of `shape` stand across a shelf, fewer at the accessibility text sizes.
    static func shelfColumns(_ shape: MidgarSidebarArt.Shape, largeText: Bool) -> Int {
        let columns = switch shape {
        case .wide: 2
        case .poster: 4
        case .icon, .cover, .circle: 3
        }
        return largeText ? min(columns, 2) : columns
    }

    static var shelfCaption: UIFont { font(.caption1, 12, .medium) }
    static var name: UIFont { font(.headline, 17, .semibold) }
    static var subtitle: UIFont { font(.footnote, 13, .regular) }
    static var initials: UIFont { font(.headline, 17, .bold) }
    static var leadAction: UIFont { font(.caption1, 12, .semibold) }
    static var leadActionMark: UIFont { font(.caption2, 11, .bold) }
    static var cardTitle: UIFont { font(.subheadline, 15, .semibold) }
    static var windowTitle: UIFont { font(.subheadline, 15, .semibold) }
    static var windowDetail: UIFont { font(.caption1, 12, .regular) }
    static var cardDetail: UIFont { font(.caption1, 12, .regular) }
    static var capsule: UIFont { font(.footnote, 13, .semibold) }
    static var premiumName: UIFont { font(.caption1, 12, .bold) }
    static var premiumTitle: UIFont { font(.title3, 22, .bold) }
    static var premiumAction: UIFont { font(.subheadline, 15, .semibold) }
    static var premiumCaption: UIFont { font(.subheadline, 15, .semibold) }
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

    /// Black or white, whichever reads better on `tint`, or on the accent, in the dark appearance the premium card has.
    static func premiumOnTint(_ tint: MidgarColor?) -> UIColor {
        readable(on: tint ?? theme.accent).uiColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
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
