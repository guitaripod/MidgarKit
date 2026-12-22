import Foundation
import MidgarCore
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
#if canImport(StoreKit)
import StoreKit
#endif

extension MidgarBoardSurroundings {
    /// The real world: this device, the App Store and the clock.
    static var live: MidgarBoardSurroundings {
        let connection = MidgarBoardConnection.shared
        return MidgarBoardSurroundings(
            facts: { await MidgarBoardDevice.facts(connection: connection.kind) },
            language: MidgarBoardDevice.language,
            version: MidgarBoardDevice.version,
            read: { await MidgarBoardReader.read($0) },
            translate: { await MidgarBoardReader.translate($0, to: $1) },
            prepare: { await MidgarBoardPictures.prepare($0) },
            listing: MidgarAppStoreLookup.live.listing,
            isOnline: { connection.isOnline },
            connections: { connection.returns() },
            days: { MidgarBoardDevice.days() }
        )
    }
}

/// Reads from the device what goes along with a report. It says what kind of device it is and how it is set up, never which one or whose.
enum MidgarBoardDevice {
    static var version: String? {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
    }

    /// The language the app speaks, which is not always the device's.
    static var language: String? {
        Bundle.main.preferredLocalizations.first
    }

    /// Yields when a new day begins and when the clock moves to another time zone. What listens stays for as long as the app runs, like the one board that asks.
    static func days() -> AsyncStream<Void> {
        AsyncStream { continuation in
            for name in [Notification.Name.NSCalendarDayChanged, .NSSystemTimeZoneDidChange] {
                _ = NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in
                    continuation.yield()
                }
            }
        }
    }

    @MainActor
    static func facts(connection: String?) async -> MidgarBoardContext {
        MidgarBoardContext(
            version: version,
            build: Bundle.main.infoDictionary?["CFBundleVersion"] as? String,
            channel: await channel(),
            system: system,
            device: model,
            language: language,
            textSize: textSize,
            assists: assists.isEmpty ? nil : assists,
            connection: connection,
            lowPower: isLowOnPower ? true : nil
        )
    }

    /// Where this copy came from: StoreKit's word where it has one, else whether the App Store left its receipt.
    private static func channel() async -> MidgarBoardChannel {
        #if targetEnvironment(simulator) || DEBUG || !canImport(StoreKit)
        return .debug
        #else
        guard let transaction = try? await AppTransaction.shared else {
            let receipt = Bundle.main.appStoreReceiptURL?.path
            return receipt.map(FileManager.default.fileExists(atPath:)) == true ? .appStore : .debug
        }
        switch transaction.unsafePayloadValue.environment {
        case .production: return .appStore
        case .sandbox: return .testFlight
        default: return .debug
        }
        #endif
    }

    private static var isLowOnPower: Bool {
        #if canImport(Darwin)
        return ProcessInfo.processInfo.isLowPowerModeEnabled
        #else
        return false
        #endif
    }

    /// The hardware's own name, such as `iPhone18,4` or `Mac16,10`.
    private static var model: String? {
        #if targetEnvironment(simulator)
        return ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"]
        #elseif os(macOS)
        return hardware("hw.model")
        #elseif canImport(Darwin)
        return hardware("hw.machine")
        #else
        return nil
        #endif
    }

    #if canImport(Darwin)
    private static func hardware(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else {
            return nil
        }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(name, &bytes, &size, nil, 0) == 0 else {
            return nil
        }
        return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
    }
    #endif

    #if canImport(UIKit)
    @MainActor
    private static var system: String {
        let device = UIDevice.current
        let name = "\(device.systemName) \(device.systemVersion)"
        return ProcessInfo.processInfo.isiOSAppOnMac ? "\(name) (Mac)" : name
    }

    /// The text size when it is not the one everyone starts with.
    @MainActor
    private static var textSize: String? {
        switch UIApplication.shared.preferredContentSizeCategory {
        case .extraSmall: return "XS"
        case .small: return "S"
        case .medium: return "M"
        case .extraLarge: return "XL"
        case .extraExtraLarge: return "XXL"
        case .extraExtraExtraLarge: return "XXXL"
        case .accessibilityMedium: return "AX1"
        case .accessibilityLarge: return "AX2"
        case .accessibilityExtraLarge: return "AX3"
        case .accessibilityExtraExtraLarge: return "AX4"
        case .accessibilityExtraExtraExtraLarge: return "AX5"
        default: return nil
        }
    }

    /// The accessibility settings that change what an app shows or how it is used.
    @MainActor
    private static var assists: [String] {
        let settings: [(String, Bool)] = [
            ("voiceover", UIAccessibility.isVoiceOverRunning),
            ("switch-control", UIAccessibility.isSwitchControlRunning),
            ("reduce-motion", UIAccessibility.isReduceMotionEnabled),
            ("reduce-transparency", UIAccessibility.isReduceTransparencyEnabled),
            ("increase-contrast", UIAccessibility.isDarkerSystemColorsEnabled),
            ("bold-text", UIAccessibility.isBoldTextEnabled),
            ("invert-colors", UIAccessibility.isInvertColorsEnabled)
        ]
        return settings.filter(\.1).map(\.0)
    }
    #elseif canImport(AppKit)
    @MainActor
    private static var system: String {
        "macOS \(numbers)"
    }

    private static var textSize: String? {
        nil
    }

    /// The accessibility settings that change what an app shows or how it is used.
    @MainActor
    private static var assists: [String] {
        let workspace = NSWorkspace.shared
        let settings: [(String, Bool)] = [
            ("voiceover", workspace.isVoiceOverEnabled),
            ("switch-control", workspace.isSwitchControlEnabled),
            ("reduce-motion", workspace.accessibilityDisplayShouldReduceMotion),
            ("reduce-transparency", workspace.accessibilityDisplayShouldReduceTransparency),
            ("increase-contrast", workspace.accessibilityDisplayShouldIncreaseContrast),
            ("invert-colors", workspace.accessibilityDisplayShouldInvertColors)
        ]
        return settings.filter(\.1).map(\.0)
    }
    #else
    private static var system: String {
        "Linux \(numbers)"
    }

    private static var textSize: String? {
        nil
    }

    private static var assists: [String] {
        []
    }
    #endif

    #if !canImport(UIKit)
    /// The system's version, without a last number that is zero.
    private static var numbers: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let parts = [version.majorVersion, version.minorVersion] + (version.patchVersion > 0 ? [version.patchVersion] : [])
        return parts.map(String.init).joined(separator: ".")
    }
    #endif
}
