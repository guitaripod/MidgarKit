/// The colours a portal is painted in: light on a dark ground, ink on a light one.
public struct MediaPortalInks: Sendable, Equatable {
    public var ground: MediaInk
    public var isDark: Bool
    /// The three that wind round each other.
    public var streams: [MediaInk]
    /// The brightest its edge gets.
    public var hot: MediaInk
    /// What a render that failed cools down through.
    public var ember: MediaInk

    /// The inks around `accent` on `ground`, or around the colours a picture left behind when there are
    /// any. Strong enough to be seen on either ground, and never so light or so dark that they are lost in it.
    public init(
        accent: MediaInk, ground: MediaInk, isDark: Bool, ember: MediaInk, picture: [MediaInk] = [],
        temper: MediaPortalTemper
    ) {
        self.ground = ground
        self.isDark = isDark
        let lightness = isDark ? 0.6...0.8 : 0.62...0.76
        let chroma = isDark ? 0.12...0.22 : 0.13...0.21
        let turns = [0.0, 0.13, -0.16]
        streams = turns.indices.map { index in
            guard index < picture.count else {
                return MediaColor.ink(accent, lightness: lightness, chroma: chroma, turn: temper.hue + turns[index])
            }
            return MediaColor.ink(picture[index], lightness: lightness, chroma: chroma)
        }
        hot = isDark
            ? MediaColor.ink(accent, lightness: 0.95...0.97, chroma: 0...0.04, turn: temper.hue)
            : MediaColor.ink(accent, lightness: 0.5...0.6, chroma: 0.17...0.24, turn: temper.hue)
        self.ember = MediaColor.ink(ember, lightness: isDark ? 0.6...0.7 : 0.55...0.65, chroma: 0.14...0.2)
    }
}
