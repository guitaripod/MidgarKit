import Foundation

/// A colour of a hero stage, in sRGB with components from 0 to 1.
public struct MidgarHeroColor: Sendable, Hashable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// Reads `0xRRGGBB`.
    public init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// How one app's hero stage looks: the light it is lit by, what drifts through it, and how its cards are hung.
///
/// A hero is the moving picture at the top of a paywall or an offer. Every app draws it with the same renderer and
/// tells it apart with a look, plus the cards it hands the stage: its own pictures, such as the listener's covers
/// or the flags a player has learned.
public struct MidgarHeroLook: Sendable, Hashable {
    /// The light behind the cards.
    public enum Atmosphere: Int, Sendable, CaseIterable {
        /// Light that pours out from behind the front card and flows, with slow rays.
        case glow
        /// Curtains of light that hang and sway.
        case aurora
        /// Clouds of dust lit from inside.
        case nebula
        /// A sun with its corona and beams.
        case sun
        /// Ribbons that cross each other like waves.
        case waves
        /// The music that plays as bars of its spectrum, mirrored with the lows in the middle, rising and falling
        /// with the sound and resting as a low ripple when nothing plays (``MidgarHeroSound``).
        case spectrum
        /// Streams of glyphs falling down columns like code on a terminal, each led by a white-hot glyph and
        /// trailing off in the palette's first colours, a far layer dimmer and slower behind a near one. A share of
        /// the streams can fall in ``glints`` instead.
        case rain
    }

    /// What drifts through the light.
    public enum Motes: Int, Sendable, CaseIterable {
        case none
        /// Specks that rise slowly and twinkle.
        case dust
        /// Points that stay where they are and twinkle.
        case stars
        /// Sparks that rise, sway and burn out.
        case embers
        /// Flakes that fall.
        case snow
    }

    /// How the cards are hung.
    public enum Arrangement: Sendable, Hashable {
        /// The first card alone, floating.
        case spotlight
        /// A hand of cards: one in front, the others fanned behind it, each taking the front in turn.
        case fan
        /// Cards on a ring that turns slowly, the nearest one largest.
        case orbit
        /// A leaning wall of cards in columns that slide past each other.
        case wall(columns: Int)
    }

    public var atmosphere: Atmosphere
    /// Up to four colours the light is mixed from. Fewer repeat.
    public var palette: [MidgarHeroColor]
    /// The palette on a light surface, where the light is drawn as a tint. Without one, ``palette``.
    public var paletteOnLight: [MidgarHeroColor]?
    public var motes: Motes
    /// How many motes drift, up to 240.
    public var moteCount: Int
    public var arrangement: Arrangement
    /// Whether the light takes its colours from the front card's own picture instead of the palette.
    public var lightFollowsCards: Bool
    /// The share of the stage's height the front card takes, from 0.2 to 0.95.
    public var cardHeight: Double
    /// Up to ``mostGlints`` colours that a share of a ``Atmosphere/rain`` light's streams fall in, cycling down each
    /// stream, so something the app wants seen, such as a power at work, shows in the light. Other lights ignore them.
    public var glints: [MidgarHeroColor]
    /// The share of the streams that fall in ``glints``, from 0 to 1. Nothing falls in them without any.
    public var glintShare: Double

    public init(
        atmosphere: Atmosphere = .glow,
        palette: [MidgarHeroColor],
        paletteOnLight: [MidgarHeroColor]? = nil,
        motes: Motes = .dust,
        moteCount: Int = 48,
        arrangement: Arrangement = .spotlight,
        lightFollowsCards: Bool = false,
        cardHeight: Double = 0.66,
        glints: [MidgarHeroColor] = [],
        glintShare: Double = 0
    ) {
        self.atmosphere = atmosphere
        self.palette = palette
        self.paletteOnLight = paletteOnLight
        self.motes = motes
        self.moteCount = min(max(moteCount, 0), Self.mostMotes)
        self.arrangement = arrangement
        self.lightFollowsCards = lightFollowsCards
        self.cardHeight = min(max(cardHeight, 0.2), 0.95)
        self.glints = Array(glints.prefix(Self.mostGlints))
        self.glintShare = min(max(glintShare, 0), 1)
    }

    public static let mostMotes = 240
    public static let mostGlints = 8
    /// The most cards a stage hangs. More are ignored.
    public static let mostCards = 12

    /// The four colours the shader mixes, for a dark or a light surface.
    func colours(onDark: Bool) -> [MidgarHeroColor] {
        let chosen = onDark ? palette : (paletteOnLight ?? palette)
        let base = chosen.isEmpty ? [MidgarHeroColor(hex: 0xFFFFFF)] : chosen
        return (0..<4).map { base[$0 % base.count] }
    }
}

/// The music a hero listens to at one moment, for the ``MidgarHeroLook/Atmosphere/spectrum`` light: its bands from
/// the lows up and its loudness, each from 0 to 1.
public struct MidgarHeroSound: Sendable, Equatable {
    /// Up to ``mostBands`` bands, evenly spaced in pitch from the lows up. Fewer leave the highs silent.
    public var bands: [Float]
    public var level: Double

    public init(bands: [Float], level: Double) {
        self.bands = Array(bands.prefix(Self.mostBands)).map { min(max($0, 0), 1) }
        self.level = min(max(level, 0), 1)
    }

    public static let mostBands = 24
    public static let silence = MidgarHeroSound(bands: [], level: 0)
}
