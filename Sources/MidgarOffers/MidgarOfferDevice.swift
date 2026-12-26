import Foundation
import MidgarCore

/// What the device knows by itself: its languages, its calendar, and the app on it.
struct MidgarOfferDevice: Sendable, Equatable {
    /// The languages the app is shown in, the best first.
    var languages: [String]
    /// `ios`, `macos`, `tvos` or `visionos`. An iPad is `ios`, as in the App Store.
    var platform: String
    var version: String
    var installedAt: Date?
    var appName: String
    var locale: Locale
    var timeZone: TimeZone

    /// This app on this device.
    static var current: MidgarOfferDevice {
        let platform = MidgarSignalsPlatform.current
        let info = Bundle.main.infoDictionary
        return MidgarOfferDevice(
            languages: Bundle.main.preferredLocalizations,
            platform: platform == "ipados" ? "ios" : platform,
            version: MidgarSignalsPlatform.bundleVersion() ?? "0",
            installedAt: MidgarSignalsInstallDate.ofThisApp(),
            appName: info?["CFBundleDisplayName"] as? String ?? info?["CFBundleName"] as? String ?? "",
            locale: Locale(identifier: Bundle.main.preferredLocalizations.first ?? Locale.current.identifier),
            timeZone: .current
        )
    }

    /// A moment's day where the person is, `2026-12-26`. Days in this form compare as text.
    func day(of moment: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: moment)
        return [(parts.year ?? 0, 4), (parts.month ?? 0, 2), (parts.day ?? 0, 2)]
            .map { number, width in String(repeating: "0", count: max(0, width - String(number).count)) + String(number) }
            .joined(separator: "-")
    }

    /// A written day as people say it, `31 December`, in the app's language.
    func spokenDay(_ day: String) -> String? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard parts.count == 3, let noon = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) else {
            return nil
        }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = timeZone
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("dMMMM")
        return formatter.string(from: noon)
    }

    /// Whether one of the names a campaign lists covers a language the app may be shown in: `pt` covers `pt-BR`, and `pt-BR` only itself.
    func speaks(_ language: String) -> Bool {
        languages.first.map { Self.covers(language, $0) } ?? false
    }

    /// The words for this person: the exact language, else the same one without its region, else English.
    func words(from all: [String: MidgarOfferWords]) -> MidgarOfferWords? {
        var name = Substring(languages.first ?? "")
        while !name.isEmpty {
            if let words = all[String(name)] {
                return words
            }
            name = name.lastIndex(of: "-").map { name[..<$0] } ?? ""
        }
        return all["en"]
    }

    private static func covers(_ wide: String, _ language: String) -> Bool {
        language == wide || language.hasPrefix(wide + "-")
    }
}
