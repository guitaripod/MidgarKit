import MidgarUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

extension MidgarTheme {
    /// The app's theme as the board wears it: every colour that words are written in reads well on the page and on a card, and better still for someone who asked the system for more contrast.
    @MainActor static var board: MidgarTheme {
        current.legible(at: wantsMoreContrast ? 7 : 4.5)
    }

    @MainActor private static var wantsMoreContrast: Bool {
        #if canImport(UIKit)
        UIAccessibility.isDarkerSystemColorsEnabled
        #else
        NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        #endif
    }
}
