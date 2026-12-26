import Foundation
import MidgarOffers
import MidgarStage
import MidgarUI

extension MidgarOfferLook {
    /// The campaign's colour, or the app's accent when it cannot be read.
    @MainActor
    var color: MidgarColor {
        Self.hex(tint).map { MidgarColor(hex: $0) } ?? MidgarTheme.current.accent
    }

    /// The light the campaign asks for behind an app's own cards, which stay hung the way the app hangs them.
    @MainActor
    func hero(hanging look: MidgarHeroLook) -> MidgarHeroLook {
        var hero = look
        hero.palette = Self.palette(color.dark)
        hero.paletteOnLight = nil
        hero.lightFollowsCards = false
        hero.glints = []
        switch atmosphere {
        case .aurora: (hero.atmosphere, hero.motes, hero.moteCount) = (.aurora, .stars, 32)
        case .embers: (hero.atmosphere, hero.motes, hero.moteCount) = (.glow, .embers, 56)
        case .stars: (hero.atmosphere, hero.motes, hero.moteCount) = (.nebula, .stars, 80)
        case .still: (hero.atmosphere, hero.motes, hero.moteCount) = (.glow, .none, 0)
        }
        return hero
    }

    /// Reads `#RRGGBB`.
    static func hex(_ tint: String) -> UInt32? {
        guard tint.hasPrefix("#"), tint.count == 7 else {
            return nil
        }
        return UInt32(tint.dropFirst(), radix: 16)
    }

    /// Four colours around one: itself, one toward each neighbour on the wheel, and a paler one for the light's heart.
    static func palette(_ color: MidgarColor.RGBA) -> [MidgarHeroColor] {
        func mixed(_ red: Double, _ green: Double, _ blue: Double) -> MidgarHeroColor {
            MidgarHeroColor(red: min(max(red, 0), 1), green: min(max(green, 0), 1), blue: min(max(blue, 0), 1))
        }
        func turned(_ share: Double) -> MidgarHeroColor {
            mixed(
                color.red * (1 - share) + color.green * share,
                color.green * (1 - share) + color.blue * share,
                color.blue * (1 - share) + color.red * share
            )
        }
        func paler(_ share: Double) -> MidgarHeroColor {
            mixed(color.red + (1 - color.red) * share, color.green + (1 - color.green) * share, color.blue + (1 - color.blue) * share)
        }
        return [mixed(color.red, color.green, color.blue), turned(0.3), paler(0.4), turned(-0.25)]
    }
}
