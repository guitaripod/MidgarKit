import Foundation
import os

/// The formatters of days, each made once: making one costs more than the rest of a message's row. Another region or time zone asks for its own, and all of them are made anew once the person changes how the device writes the time.
enum BoardDates {
    private struct Kind: Hashable {
        let locale: Locale
        let zone: TimeZone
        let hasHour: Bool
    }

    private static let most = 8
    private static let made = OSAllocatedUnfairLock(initialState: [Kind: DateFormatter]())
    /// Listens from the first formatter on for as long as the app runs.
    private static let listening: Void = {
        _ = NotificationCenter.default.addObserver(forName: NSLocale.currentLocaleDidChangeNotification, object: nil, queue: nil) { _ in
            made.withLock { $0.removeAll() }
        }
    }()

    static func formatter(_ locale: Locale = .current, zone: TimeZone = .current, hasHour: Bool = false) -> DateFormatter {
        _ = listening
        let kind = Kind(locale: locale, zone: zone, hasHour: hasHour)
        return made.withLock { made in
            if let formatter = made[kind] {
                return formatter
            }
            if made.count >= most {
                made.removeAll()
            }
            let formatter = make(kind)
            made[kind] = formatter
            return formatter
        }
    }

    /// Days stand alone wherever the board names one, so they begin with a capital in the languages that write "aujourd'hui".
    private static func make(_ kind: Kind) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = kind.locale
        formatter.timeZone = kind.zone
        formatter.dateStyle = .medium
        formatter.timeStyle = kind.hasHour ? .short : .none
        formatter.doesRelativeDateFormatting = true
        formatter.formattingContext = .beginningOfSentence
        return formatter
    }
}
