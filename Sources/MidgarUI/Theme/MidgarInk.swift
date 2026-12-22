import Foundation

/// The colour words take on a fill, so that a button or a bubble in an app's accent reads well whatever that accent is.
extension MidgarColor {
    private static let white = RGBA(hex: 0xFFFFFF)
    private static let black = RGBA(hex: 0x000000)
    /// The contrast WCAG asks of words of any size. One of the two inks has it on every colour there is.
    private static let readable = 4.5

    /// White where that reads well on this colour, black where it does not, for each appearance on its own.
    package var ink: MidgarColor {
        MidgarColor(light: Self.ink(on: light), dark: Self.ink(on: dark))
    }

    private static func ink(on ground: RGBA) -> RGBA {
        contrast(white, ground) >= readable ? white : black
    }

    /// This colour where words in it read well on every one of the grounds, else only as much darker or lighter as that takes. A pale accent or a system green on white is a fine fill and a poor ink.
    package func legible(on grounds: [MidgarColor], at ratio: Double = 4.5) -> MidgarColor {
        MidgarColor(light: Self.legible(light, on: grounds.map(\.light), at: ratio), dark: Self.legible(dark, on: grounds.map(\.dark), at: ratio))
    }

    private static func legible(_ color: RGBA, on grounds: [RGBA], at ratio: Double) -> RGBA {
        func worst(_ shade: RGBA) -> Double {
            grounds.map { contrast(shade.over($0), $0) }.min() ?? 21
        }
        let end = worst(white) > worst(black) ? white : black
        return stride(from: 0, through: 1, by: 0.05).lazy.map { color.nearing(end, by: $0) }.first { worst($0) >= ratio } ?? end
    }

    /// The contrast of two opaque colours as WCAG counts it, from 1 to 21.
    package static func contrast(_ one: RGBA, _ other: RGBA) -> Double {
        let levels = [luminance(one), luminance(other)].sorted()
        return (levels[1] + 0.05) / (levels[0] + 0.05)
    }

    private static func luminance(_ color: RGBA) -> Double {
        func linear(_ part: Double) -> Double {
            part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }
}

private extension MidgarColor.RGBA {
    /// What a translucent colour looks like on an opaque ground.
    func over(_ ground: Self) -> Self {
        Self(
            red: red * alpha + ground.red * (1 - alpha),
            green: green * alpha + ground.green * (1 - alpha),
            blue: blue * alpha + ground.blue * (1 - alpha)
        )
    }

    func nearing(_ end: Self, by part: Double) -> Self {
        Self(
            red: red + (end.red - red) * part,
            green: green + (end.green - green) * part,
            blue: blue + (end.blue - blue) * part,
            alpha: alpha + (end.alpha - alpha) * part
        )
    }
}

extension MidgarTheme {
    /// The theme with every colour that words are written in at least this readable on its background and on its surfaces. The accent stays what it is, for fills; words are written in `accentWords`.
    package func legible(at ratio: Double = 4.5) -> MidgarTheme {
        let grounds = [background, surface]
        var theme = self
        for path in [\MidgarTheme.label, \.secondaryLabel, \.success, \.warning, \.destructive] {
            theme[keyPath: path] = self[keyPath: path].legible(on: grounds, at: ratio)
        }
        return theme
    }

    /// The accent for words that can be tapped, which stand on the background or on a surface rather than on a fill.
    package var accentWords: MidgarColor {
        accent.legible(on: [background, surface])
    }
}
