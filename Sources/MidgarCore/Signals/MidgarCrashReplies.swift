import Foundation

/// What an app tells the person about a crash or freeze their device reported: that the report reached the developer, that this version fixes it, or that an update on the App Store does.
public struct MidgarCrashReply: Sendable, Equatable {
    public enum Fault: String, Sendable, Codable {
        case crash, hang
    }

    public enum News: Sendable, Equatable {
        /// The report reached the developer.
        case received
        /// The version the person runs fixes it.
        case fixedHere(version: String)
        /// A version the App Store offers fixes it; `storeURL` is the app's page.
        case fixedInUpdate(version: String, storeURL: URL)
    }

    public let fault: Fault
    public let news: News
    /// The reported faults this reply speaks for, marked told once it is shown.
    package let fingerprints: [String]

    public init(fault: Fault, news: News) {
        self.init(fault: fault, news: news, fingerprints: [])
    }

    init(fault: Fault, news: News, fingerprints: [String]) {
        self.fault = fault
        self.news = news
        self.fingerprints = fingerprints
    }
}

/// One crash or freeze the server took from this device: its fingerprint, the app version it happened in (the one that sent it when MetricKit did not say), the UTC day it was sent, whether the person was told it arrived, and the version that fixes it once the server names one.
struct MidgarReportedFault: Codable, Sendable, Equatable {
    var fingerprint: String
    var fault: MidgarCrashReply.Fault
    var version: String?
    var day: String
    var acknowledged = false
    var fixedIn: String?
}

/// Shows crash replies. MidgarCore never draws: MidgarUI installs the presenter (`MidgarCrashReplies.install()`), and while none is installed nothing is asked of the server and nothing is marked told. The lock guards the one field, which is what makes the unchecked conformance sound.
public final class MidgarCrashReplyPresenter: @unchecked Sendable {
    /// Shows a reply and answers whether the person saw it.
    public typealias Present = @MainActor @Sendable (MidgarCrashReply) async -> Bool

    private static let shared = MidgarCrashReplyPresenter()
    private let lock = NSLock()
    private var present: Present?

    /// The presenter in use, or nil when the app shows no crash replies.
    public static var current: Present? {
        get { shared.lock.withLock { shared.present } }
        set { shared.lock.withLock { shared.present = newValue } }
    }
}

/// The rules of crash replies, apart from any I/O so they are tested on their own.
///
/// - A crash or freeze the server took is kept for 90 days, at most eight at a time, the newest kept.
/// - The person is told once that their reports arrived, the next time the app is in front after they left.
/// - The server is asked at most once a UTC day which of them are fixed, and only while one is not known fixed.
/// - A fix is told once: "fixed in this version" when the app runs that version or later, "fixed in X" with the App Store page once the App Store offers X (asked at most once a day), and never when the fault happened in that version or a later one, since the fix then did not hold for this person.
package enum MidgarCrashReplies {
    static let keptDays = 90
    static let maximumKept = 8

    /// The faults after a batch of cards was taken: each crash or hang the server named joins the list with the version it happened in, or `version`, the one that sent it, when its card names none; a fingerprint already on it is not added twice (``again(_:in:)``), and the oldest go past eight.
    static func noting(_ cards: [MidgarCrashCard], faults: [String?], version: String?, day: String, in reported: [MidgarReportedFault]) -> [MidgarReportedFault] {
        var kept = reported
        for (card, fingerprint) in zip(cards, faults) {
            guard let fingerprint, isFingerprint(fingerprint), let fault = MidgarCrashReply.Fault(rawValue: card.kind.rawValue) else {
                continue
            }
            let crashed = card.version ?? version
            if let index = kept.firstIndex(where: { $0.fingerprint == fingerprint }) {
                kept[index] = again(kept[index], in: crashed)
            } else {
                kept.append(MidgarReportedFault(fingerprint: fingerprint, fault: fault, version: crashed, day: day))
            }
        }
        return Array(kept.suffix(maximumKept))
    }

    /// A fault on the list that happened again: it takes the newest version it happened in, and a fix that version already carries is forgotten, since it did not hold for this person.
    private static func again(_ fault: MidgarReportedFault, in version: String?) -> MidgarReportedFault {
        guard let version, isVersion(version), compare(version, fault.version ?? "0") == .orderedDescending else {
            return fault
        }
        var repeated = fault
        repeated.version = version
        if let fix = fault.fixedIn, compare(version, fix) != .orderedAscending {
            repeated.fixedIn = nil
        }
        return repeated
    }

    /// The faults still worth a reply on `today`: those sent in the last ninety days.
    static func pruned(_ reported: [MidgarReportedFault], today: String) -> [MidgarReportedFault] {
        guard let cutoff = shifted(today, byDays: -keptDays) else {
            return reported
        }
        return reported.filter { $0.day >= cutoff }
    }

    /// The fingerprints of `POST /diagnostics`'s answer in the order sent, or every one nil when the answer names none.
    static func faults(in data: Data, count: Int) -> [String?] {
        struct Answer: Decodable {
            var faults: [String?]?
        }
        let faults = (try? JSONDecoder().decode(Answer.self, from: data))?.faults ?? []
        return faults.count == count ? faults : [String?](repeating: nil, count: count)
    }

    /// The fixed faults of `GET /diagnostics/status`'s answer, fingerprint to version; nil when the answer cannot be read.
    static func fixes(in data: Data) -> [String: String]? {
        struct Answer: Decodable {
            var fixed: [String: String]
        }
        return (try? JSONDecoder().decode(Answer.self, from: data))?.fixed.filter { isFingerprint($0.key) && isVersion($0.value) }
    }

    /// The faults the server has not named fixed yet, which the next question asks about.
    static func unresolved(_ reported: [MidgarReportedFault]) -> [MidgarReportedFault] {
        reported.filter { $0.fixedIn == nil }
    }

    /// The faults with what the server answered: a fixed one takes its version, and one that happened in that version or a later one is dropped, since the fix did not hold for this person.
    static func applying(_ fixed: [String: String], to reported: [MidgarReportedFault]) -> [MidgarReportedFault] {
        reported.compactMap { fault in
            guard let version = fixed[fault.fingerprint] else {
                return fault
            }
            if let crashed = fault.version, isVersion(crashed), compare(crashed, version) != .orderedAscending {
                return nil
            }
            var fixedFault = fault
            fixedFault.fixedIn = version
            return fixedFault
        }
    }

    /// The reply that the reports arrived, while one was not told yet: for every fault not acknowledged, in the words of the newest of them.
    static func receivedReply(_ reported: [MidgarReportedFault]) -> MidgarCrashReply? {
        let unacknowledged = reported.filter { !$0.acknowledged }
        guard let newest = unacknowledged.last else {
            return nil
        }
        return MidgarCrashReply(fault: newest.fault, news: .received, fingerprints: unacknowledged.map(\.fingerprint))
    }

    /// The fixed fault to tell about and its version: one this version fixes first, else the one with the lowest fixing version.
    static func fixedFault(_ reported: [MidgarReportedFault], running: String?) -> MidgarReportedFault? {
        let fixed = reported.filter { $0.fixedIn != nil }
        if let running, isVersion(running), let here = fixed.first(where: { compare(running, $0.fixedIn ?? "") != .orderedAscending }) {
            return here
        }
        return fixed.min { compare($0.fixedIn ?? "", $1.fixedIn ?? "") == .orderedAscending }
    }

    /// Every fault the same version fixes, so one reply speaks for all of them.
    static func fixedBy(_ version: String, in reported: [MidgarReportedFault]) -> [String] {
        reported.filter { $0.fixedIn == version }.map(\.fingerprint)
    }

    /// The faults once a reply was shown: a "received" reply acknowledges its faults, a fix reply removes them.
    static func told(_ reply: MidgarCrashReply, in reported: [MidgarReportedFault]) -> [MidgarReportedFault] {
        switch reply.news {
        case .received:
            reported.map { fault in
                var told = fault
                told.acknowledged = told.acknowledged || reply.fingerprints.contains(fault.fingerprint)
                return told
            }
        case .fixedHere, .fixedInUpdate:
            reported.filter { !reply.fingerprints.contains($0.fingerprint) }
        }
    }

    /// Two dotted versions compared number by number, `2.10` after `2.9`, a missing part as zero.
    package static func compare(_ left: String, _ right: String) -> ComparisonResult {
        let lhs = left.split(separator: ".").map { Int($0) ?? 0 }
        let rhs = right.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(lhs.count, rhs.count) {
            let (a, b) = (index < lhs.count ? lhs[index] : 0, index < rhs.count ? rhs[index] : 0)
            if a != b {
                return a < b ? .orderedAscending : .orderedDescending
            }
        }
        return .orderedSame
    }

    package static func isVersion(_ text: String) -> Bool {
        text.range(of: #"^\d{1,4}(\.\d{1,4}){0,3}$"#, options: .regularExpression) != nil
    }

    static func isFingerprint(_ text: String) -> Bool {
        text.range(of: "^[0-9a-f]{16}$", options: .regularExpression) != nil
    }

    /// A `YYYY-MM-DD` UTC day moved by some days, or nil when it is not such a day.
    private static func shifted(_ day: String, byDays days: Int) -> String? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])), let moved = calendar.date(byAdding: .day, value: days, to: date) else {
            return nil
        }
        return MidgarSignals.dayKey(moved)
    }
}
