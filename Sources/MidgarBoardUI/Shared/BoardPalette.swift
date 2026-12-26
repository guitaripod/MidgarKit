import Foundation
import MidgarUI

/// The colours the board brings along. Everything else it shows wears the app's own theme.
enum BoardPalette {
    static let shell = MidgarColor(hex: 0xF06A50)
    static let shellShade = MidgarColor(hex: 0xC8361F)
    static let spot = MidgarColor(lightHex: 0x2B2523, darkHex: 0x231D1B)
    static let head = MidgarColor(lightHex: 0x2B2523, darkHex: 0x4B423E)
    static let limb = MidgarColor(lightHex: 0x3A3330, darkHex: 0x8C8078)
    static let eye = MidgarColor(hex: 0xFFFFFF)
    static let wing = MidgarColor(light: MidgarColor.RGBA(hex: 0x9FB6C4, alpha: 0.55), dark: MidgarColor.RGBA(hex: 0xDCE9F2, alpha: 0.45))

    static let gold = MidgarColor(hex: 0xFFE08A)
    static let goldShade = MidgarColor(hex: 0xF5A524)

    static let leaf = MidgarColor(lightHex: 0xA5D38C, darkHex: 0x5C8F58)
    static let leafShade = MidgarColor(lightHex: 0x5FA45B, darkHex: 0x2C5533)
    static let leafVein = MidgarColor(light: MidgarColor.RGBA(hex: 0xFFFFFF, alpha: 0.5), dark: MidgarColor.RGBA(hex: 0xFFFFFF, alpha: 0.2))
}
