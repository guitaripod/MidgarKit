import Foundation

/// The names of the calendar periods one moment falls in: `2026-10-25`, `2026-W43` and `2026-10`.
struct MidgarSignalPeriodKeys: Sendable, Equatable {
    /// The day these names hold for, from one UTC midnight to the next.
    let validFrom: Date
    let validUntil: Date
    let day: String
    let week: String
    let month: String

    init(at date: Date) {
        let calendar = MidgarSignals.activityCalendar
        validFrom = calendar.startOfDay(for: date)
        validUntil = calendar.date(byAdding: .day, value: 1, to: validFrom) ?? date
        day = MidgarSignals.periodKey(.day, at: date, calendar: calendar)
        week = MidgarSignals.periodKey(.week, at: date, calendar: calendar)
        month = MidgarSignals.periodKey(.month, at: date, calendar: calendar)
    }

    func contains(_ date: Date) -> Bool {
        date >= validFrom && date < validUntil
    }

    func key(for period: MidgarActivePeriod) -> String {
        switch period {
        case .day: return day
        case .week: return week
        case .month: return month
        }
    }

    /// Whether `mark` is the current period of any kind, which is what keeps a ledger entry alive.
    func isCurrent(_ mark: String) -> Bool {
        mark == day || mark == week || mark == month
    }

    /// The current period of the kind `mark` names: this week for `2026-W43`, this month for `2026-10`, today for `2026-10-25`.
    func current(inPlaceOf mark: String) -> String {
        if mark.contains("W") {
            return week
        }
        return mark.count == month.count ? month : day
    }
}

extension MidgarSignals {
    /// The ISO 8601 calendar in UTC, the one the server files events under: it knows only the UTC day an event arrives on, and a week starts on Monday. Naming periods the same way here is what keeps an install to one count in each of them. In the device's own zone, an evening in New York and the morning after are two days on the device and one on the server, which then counted the install twice.
    static let activityCalendar: Calendar = {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// The name of the period `date` falls in: `2026-10-25`, `2026-W43` or `2026-10`.
    static func periodKey(_ period: MidgarActivePeriod, at date: Date, calendar: Calendar) -> String {
        switch period {
        case .day:
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        case .week:
            let parts = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
            return String(format: "%04d-W%02d", parts.yearForWeekOfYear ?? 0, parts.weekOfYear ?? 0)
        case .month:
            let parts = calendar.dateComponents([.year, .month], from: date)
            return String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
        }
    }
}
