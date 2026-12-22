import SwiftUI
import Testing
#if canImport(UIKit)
import UIKit
#endif
@testable import MidgarUI

/// Counts announcements; only ever touched on the posting thread.
private final class Heard: @unchecked Sendable {
    var count = 0
}

@Suite struct ThemeTests {
    @Test func moduleName() {
        #expect(MidgarUIModule.name == "MidgarUI")
    }

    @Test func hexReadsChannels() {
        let color = MidgarColor.RGBA(hex: 0xFF8000)
        #expect(color.red == 1)
        #expect(abs(color.green - 128.0 / 255.0) < 0.0001)
        #expect(color.blue == 0)
        #expect(color.alpha == 1)
    }

    @Test func colorResolvesPerAppearance() {
        let color = MidgarColor(lightHex: 0xFFFFFF, darkHex: 0x000000)
        #expect(color.resolved(isDark: false).red == 1)
        #expect(color.resolved(isDark: true).red == 0)
    }

    @Test func opacityScalesBothAppearances() {
        let color = MidgarColor(lightHex: 0xFFFFFF, darkHex: 0x000000).opacity(0.5)
        #expect(color.light.alpha == 0.5)
        #expect(color.dark.alpha == 0.5)
    }

    @Test func accentIsPerApp() {
        let green = MidgarColor(hex: 0x00AA55)
        let theme = MidgarTheme(accent: green)
        #expect(theme.accent == green)
        #expect(theme.background == MidgarTheme.standard.background)
        #expect(theme != MidgarTheme.standard)
    }

    @Test func semanticColorsDifferBetweenAppearances() {
        let theme = MidgarTheme.standard
        for color in [theme.background, theme.surface, theme.label, theme.destructive, theme.success, theme.warning] {
            #expect(color.light != color.dark)
        }
    }

    @Test func inkReadsWellOnEveryAccent() {
        let steps = stride(from: 0.0, through: 1.0, by: 0.05).map { $0 }
        for red in steps {
            for green in steps {
                for blue in steps {
                    let ground = MidgarColor.RGBA(red: red, green: green, blue: blue)
                    let ink = MidgarColor(light: ground, dark: ground).ink.light
                    if MidgarColor.contrast(ink, ground) < 4.5 {
                        Issue.record("no ink reads on \(red) \(green) \(blue)")
                    }
                }
            }
        }
        #expect(MidgarColor(hex: 0x1A5FD0).ink.light.red == 1)
        #expect(MidgarColor(hex: 0xFAC74D).ink.light.red == 0)
        #expect(abs(MidgarColor.contrast(MidgarColor.RGBA(hex: 0xFFFFFF), MidgarColor.RGBA(hex: 0x000000)) - 21) < 0.001)
    }

    @Test func wordsReadWellInEveryColourAThemeCanHave() {
        let accents: [UInt32] = [0xF2C14E, 0xFFFFFF, 0x000000, 0x34C759, 0xFF3B30, 0x5B5BD6, 0xE8622C, 0x00FFFF]
        for accent in accents {
            for theme in [MidgarTheme(accent: MidgarColor(hex: accent)), MidgarTheme(accent: MidgarColor(hex: accent), background: MidgarColor(lightHex: 0xF6EDDD, darkHex: 0x101418), surface: MidgarColor(lightHex: 0xFFF9EE, darkHex: 0x24303A))] {
                for (ratio, worn) in [(4.5, theme.legible()), (7, theme.legible(at: 7))] {
                    for color in [worn.label, worn.secondaryLabel, worn.success, worn.warning, worn.destructive] {
                        for ground in [theme.background, theme.surface] {
                            #expect(MidgarColor.contrast(seen(color.light, on: ground.light), ground.light) >= ratio)
                            #expect(MidgarColor.contrast(seen(color.dark, on: ground.dark), ground.dark) >= ratio)
                        }
                    }
                    #expect(worn.accent == theme.accent)
                }
                #expect(MidgarColor.contrast(theme.accentWords.light, theme.surface.light) >= 4.5)
                #expect(MidgarColor.contrast(theme.accentWords.dark, theme.background.dark) >= 4.5)
            }
        }
    }

    @Test func aColourThatReadsWellAlreadyStaysAsItIs() {
        let blue = MidgarColor(lightHex: 0x1A5FD0, darkHex: 0x8E8EF0)
        #expect(blue.legible(on: [MidgarColor(lightHex: 0xFFFFFF, darkHex: 0x000000)]) == blue)
    }

    private func seen(_ color: MidgarColor.RGBA, on ground: MidgarColor.RGBA) -> MidgarColor.RGBA {
        func part(_ one: Double, _ other: Double) -> Double { one * color.alpha + other * (1 - color.alpha) }
        return MidgarColor.RGBA(red: part(color.red, ground.red), green: part(color.green, ground.green), blue: part(color.blue, ground.blue))
    }

    @Test func spacingAndRadiusAreOrdered() {
        let spacing = MidgarSpacing()
        let values = [spacing.xxs, spacing.xs, spacing.s, spacing.m, spacing.l, spacing.xl, spacing.xxl]
        #expect(values == values.sorted())
        let radius = MidgarRadius()
        #expect([radius.small, radius.medium, radius.large, radius.card] == [8, 12, 16, 20])
    }

    @Test func typeScaleMapsEveryStyleToDynamicType() {
        #expect(MidgarTextStyle.allCases.count == 10)
        #expect(MidgarTextStyle.largeTitle.swiftUI == .largeTitle)
        #expect(MidgarTextStyle.title.swiftUI == .title)
        #expect(MidgarTextStyle.caption.swiftUI == .caption)
        let sizes = MidgarTextStyle.allCases.map(\.defaultPointSize)
        #expect(sizes.first! > sizes.last!)
    }

    @Test @MainActor func installedThemeIsCurrent() {
        let previous = MidgarTheme.current
        defer { MidgarTheme.install(previous, center: NotificationCenter()) }
        let theme = MidgarTheme(accent: MidgarColor(hex: 0x123456))
        MidgarTheme.install(theme, center: NotificationCenter())
        #expect(MidgarTheme.current == theme)
    }

    @Test @MainActor func installingAnotherThemeAnnouncesItAndTheSameOneDoesNot() {
        let center = NotificationCenter()
        let previous = MidgarTheme.current
        defer { MidgarTheme.install(previous, center: center) }
        let heard = Heard()
        let observer = center.addObserver(forName: MidgarTheme.didChange, object: nil, queue: nil) { _ in heard.count += 1 }
        defer { center.removeObserver(observer) }
        let theme = MidgarTheme(accent: MidgarColor(hex: 0x654321))
        MidgarTheme.install(theme, center: center)
        MidgarTheme.install(theme, center: center)
        #expect(heard.count == 1)
    }

    #if canImport(UIKit)
    @Test func aDynamicColourBecomesItsLightAndDarkValues() {
        let dynamic = UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0, green: 0, blue: 1, alpha: 1) : UIColor(red: 1, green: 0, blue: 0, alpha: 1) }
        let color = MidgarColor(dynamic)
        #expect(color.light == MidgarColor.RGBA(red: 1, green: 0, blue: 0))
        #expect(color.dark == MidgarColor.RGBA(red: 0, green: 0, blue: 1))
    }
    #elseif canImport(AppKit)
    @Test func aDynamicColourBecomesItsLightAndDarkValues() {
        let dynamic = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 0.5) : NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        }
        let color = MidgarColor(dynamic)
        #expect(color.light == MidgarColor.RGBA(red: 1, green: 0, blue: 0))
        #expect(color.dark == MidgarColor.RGBA(red: 0, green: 0, blue: 1, alpha: 0.5))
    }

    @Test func theMacsOwnAccentBecomesAColour() {
        let color = MidgarColor(NSColor.controlAccentColor)
        #expect(color.light.alpha == 1 && color.dark.alpha == 1)
    }
    #endif

    @Test @MainActor func platformFontsExistForEveryStyle() {
        let theme = MidgarTheme(fontDesign: .rounded)
        for style in MidgarTextStyle.allCases {
            #if canImport(UIKit)
            #expect(theme.uiFont(style).pointSize > 0)
            #elseif canImport(AppKit)
            #expect(theme.nsFont(style).pointSize > 0)
            #endif
        }
    }
}
