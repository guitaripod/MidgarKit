import Foundation

/// A colour as three channels from 0 to 1 in sRGB, for code that draws where no toolkit's colours are.
public struct MediaInk: Sendable, Equatable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public init?(hex: String) {
        let digits = hex.hasPrefix("#") ? hex.dropFirst() : Substring(hex)
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        self.init(
            red: Double((value >> 16) & 0xff) / 255, green: Double((value >> 8) & 0xff) / 255, blue: Double(value & 0xff) / 255)
    }

    /// The furthest apart any channel of the two is.
    public func distance(to other: MediaInk) -> Double {
        max(abs(red - other.red), abs(green - other.green), abs(blue - other.blue))
    }

    /// How light it looks, for telling a light ground from a dark one.
    public var luma: Double { red * 0.21 + green * 0.72 + blue * 0.07 }
}

/// Colours worked on in OKLab, where a step looks as large in every hue.
enum MediaColor {
    /// The colour with its lightness and its strength brought inside those bounds and its hue turned by `turn` of the whole
    /// circle: another ink from the same pot.
    static func ink(
        _ color: MediaInk, lightness: ClosedRange<Double>, chroma: ClosedRange<Double>, turn: Double = 0
    ) -> MediaInk {
        var lab = OKLab(color)
        let strength = (lab.a * lab.a + lab.b * lab.b).squareRoot()
        let hue = atan2(lab.b, lab.a) + turn * 2 * .pi
        let wanted = min(max(strength, chroma.lowerBound), chroma.upperBound)
        lab.lightness = min(max(lab.lightness, lightness.lowerBound), lightness.upperBound)
        lab.a = cos(hue) * wanted
        lab.b = sin(hue) * wanted
        return lab.ink
    }

    /// Where a colour stands on the colour circle, 0..<1, and how strong it is.
    static func hue(of color: MediaInk) -> (turn: Double, chroma: Double) {
        let lab = OKLab(color)
        let turn = atan2(lab.b, lab.a) / (2 * .pi)
        return (turn < 0 ? turn + 1 : turn, (lab.a * lab.a + lab.b * lab.b).squareRoot())
    }

    private static func linear(_ channel: Double) -> Double {
        channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }

    private static func encode(_ channel: Double) -> Double {
        let kept = min(max(channel, 0), 1)
        return kept <= 0.0031308 ? kept * 12.92 : 1.055 * pow(kept, 1 / 2.4) - 0.055
    }

    private struct OKLab {
        var lightness: Double
        var a: Double
        var b: Double

        init(_ color: MediaInk) {
            let red = linear(color.red), green = linear(color.green), blue = linear(color.blue)
            let long = cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue)
            let medium = cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue)
            let short = cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue)
            lightness = 0.2104542553 * long + 0.7936177850 * medium - 0.0040720468 * short
            a = 1.9779984951 * long - 2.4285922050 * medium + 0.4505937099 * short
            b = 0.0259040371 * long + 0.7827717662 * medium - 0.8086757660 * short
        }

        var ink: MediaInk {
            let long = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
            let medium = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
            let short = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
            return MediaInk(
                red: encode(4.0767416621 * long - 3.3077115913 * medium + 0.2309699292 * short),
                green: encode(-1.2684380046 * long + 2.6097574011 * medium - 0.3413193965 * short),
                blue: encode(-0.0041960863 * long - 0.7034186147 * medium + 1.7076147010 * short))
        }
    }
}
