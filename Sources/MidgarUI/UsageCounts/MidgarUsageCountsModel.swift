import Foundation
import MidgarCore

/// What the Usage Counts screen shows, as settings sections: the switch and what it does, the events this app may send by how often, what a crash report holds, this app's public numbers when they could be read, and the link to all of Midgar's numbers.
@MainActor
final class MidgarUsageCountsModel: ObservableObject {
    static let allNumbersURL = URL(string: "https://midgarcorp.cc/open")!

    /// The registry slug of the app, or nil when the app has not configured signals.
    let appID: String?
    /// The catalog events this app sends, in registry order.
    let events: [MidgarSignalCatalog.Entry]
    /// Whether the screen ends with the link to all of Midgar's numbers, a page outside the app.
    let linksOut: Bool
    /// This app's latest finished week, or nil until it is read, and for good when it cannot be: the section is then left out.
    @Published private(set) var numbers: MidgarAppNumbers?
    /// The UTC day (`YYYY-MM-DD`) the last crash report left, or nil when none has or it was forgotten with the counts.
    @Published private(set) var lastCrashReportDay: String?
    @Published private var revision = 0

    private let loader: any MidgarPublicStatsLoading
    private let crashReportDay: () -> String?
    private var hasStartedLoading = false
    private var switchRow: MidgarSettingsRow

    /// - Parameters:
    ///   - appID: The app's registry slug. Defaults to the one the app configured ``MidgarSignals`` with.
    ///   - catalog: The events to choose from. Defaults to the generated catalog.
    ///   - switchRow: The switch. Defaults to ``MidgarSettingsRow/usageCounts()``, which reads and sets ``MidgarSignals/isEnabled``.
    ///   - loader: Where the public numbers come from.
    ///   - crashReportDay: The day the last crash report left. Defaults to what ``MidgarSignals`` keeps.
    ///   - linksOut: Whether the screen ends with the link to all of Midgar's numbers. A Kids Category app passes false, since nothing in it may leave the app without a grown-up.
    init(
        appID: String? = MidgarSignals.appID,
        catalog: [MidgarSignalCatalog.Entry] = MidgarSignalCatalog.entries,
        switchRow: MidgarSettingsRow = .usageCounts(),
        loader: any MidgarPublicStatsLoading = MidgarPublicStatsClient(),
        crashReportDay: @escaping () -> String? = { MidgarSignals.lastCrashReportDay },
        linksOut: Bool = true
    ) {
        self.appID = appID
        self.crashReportDay = crashReportDay
        self.lastCrashReportDay = crashReportDay()
        self.linksOut = linksOut
        self.events = catalog.allowed(for: appID)
        self.loader = loader
        self.switchRow = switchRow
        self.switchRow = refreshing(switchRow)
    }

    /// Whether usage counts are on right now.
    var isEnabled: Bool {
        guard case .toggle(let get, _) = switchRow.kind else {
            return true
        }
        return get()
    }

    /// The sections in the order the screen shows them. Most of their titles are sentences, so all of them are shown as written.
    var sections: [MidgarSettingsSection] {
        let shown = [switchSection] + eventSections + [crashReportSection, numbersSection, allNumbersSection].compactMap { $0 }
        return shown.map { section in
            var section = section
            section.keepsTitleCase = true
            return section
        }
    }

    /// Reads the day of the last crash report each time the screen comes on, and the public numbers once. A failure, a timeout or an answer without this app leaves the numbers out; nothing is retried while the screen is open. Without a slug nothing is requested.
    func load() async {
        lastCrashReportDay = crashReportDay()
        guard !hasStartedLoading, let appID else {
            return
        }
        hasStartedLoading = true
        do {
            numbers = try await loader.loadStats().latestWeek(for: appID)
        } catch {
            numbers = nil
            if Task.isCancelled {
                hasStartedLoading = false
            } else {
                MidgarLog.notice("usage counts: the public numbers could not be read", category: .network)
            }
        }
    }

    /// The switch, and under it what usage counts are and what turning them off does, or, once they are off, that nothing below is sent.
    private var switchSection: MidgarSettingsSection {
        MidgarSettingsSection(
            id: "midgar.usageCounts.switch",
            footer: [MidgarUIStrings.usageCountsIntro, isEnabled ? MidgarUIStrings.usageCountsSwitchFooter : MidgarUIStrings.nothingIsSent].joined(separator: "\n\n"),
            rows: [switchRow]
        )
    }

    /// The events by how often an install may send them, the rarest first. How often is the section's title, so no row has to repeat it.
    private var eventSections: [MidgarSettingsSection] {
        Self.rarestFirst.compactMap { uniqueness in
            let rows = events.filter { $0.uniqueness == uniqueness }.map(Self.row(for:))
            guard !rows.isEmpty else {
                return nil
            }
            return MidgarSettingsSection(id: "midgar.usageCounts.events.\(uniqueness.rawValue)", title: MidgarUIStrings.frequency(of: uniqueness), rows: rows)
        }
    }

    private static let rarestFirst: [MidgarSignal.Uniqueness] = [.perPeriod, .lifetime, .monthly, .weekly, .daily, .each]

    /// For an app that sends crash reports: one row that says exactly what a report holds and, once one has left, the day the last did. A crash report is not a count, so it is not among the events above. The app that counts its crashes is the one that sends reports of them.
    private var crashReportSection: MidgarSettingsSection? {
        guard events.contains(where: { $0.name == "health.crashed" }) else {
            return nil
        }
        let what = MidgarSettingsRow(id: "midgar.usageCounts.crashReports", title: MidgarUIStrings.crashReports, subtitle: MidgarUIStrings.crashReportsDetail)
        let last = lastCrashReportDay.map { MidgarSettingsRow.info(id: "midgar.usageCounts.crashReports.last", title: MidgarUIStrings.lastReportSent, detail: Self.display(day: $0)) }
        return MidgarSettingsSection(id: "midgar.usageCounts.crashReports", rows: [what, last].compactMap { $0 })
    }

    /// A UTC day in the person's language, or the day as it is when it is not a date.
    static func display(day: String) -> String {
        guard let date = MidgarAppNumbers.date(from: day) else {
            return day
        }
        let utc = TimeZone(identifier: "UTC") ?? .gmt
        return date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: utc))
    }

    private var numbersSection: MidgarSettingsSection? {
        guard let numbers else {
            return nil
        }
        let rows = [
            numbers.weeklyActiveInstalls.map { Self.numberRow("weekly", MidgarUIStrings.weeklyActiveInstalls, $0) },
            numbers.newInstalls.map { Self.numberRow("new", MidgarUIStrings.newInstalls, $0) }
        ].compactMap { $0 }
        return MidgarSettingsSection(
            id: "midgar.usageCounts.numbers",
            title: MidgarUIStrings.thisAppsNumbers,
            footer: MidgarUIStrings.finishedWeek(starting: numbers.weekStartingDisplay),
            rows: rows
        )
    }

    private var allNumbersSection: MidgarSettingsSection? {
        guard linksOut else {
            return nil
        }
        return MidgarSettingsSection(
            id: "midgar.usageCounts.all",
            rows: [
                .link(id: "midgar.usageCounts.all.link", title: MidgarUIStrings.allOfMidgarsNumbers, systemImage: "arrow.up.right.square", url: Self.allNumbersURL)
            ]
        )
    }

    /// One event: its purpose in plain words, and whether it carries the install week.
    private static func row(for entry: MidgarSignalCatalog.Entry) -> MidgarSettingsRow {
        MidgarSettingsRow(
            id: "midgar.usageCounts.event.\(entry.name)",
            title: MidgarUIStrings.purpose(of: entry),
            subtitle: entry.carriesCohort ? MidgarUIStrings.installWeekNote : nil
        )
    }

    private static func numberRow(_ id: String, _ title: String, _ count: MidgarPublicStats.Count) -> MidgarSettingsRow {
        .info(id: "midgar.usageCounts.numbers.\(id)", title: title, detail: count.display)
    }

    /// The same switch, drawing the screen again after it is flipped so the words under it say whether counts are sent. Turning counts off forgets the last crash report with them.
    private func refreshing(_ row: MidgarSettingsRow) -> MidgarSettingsRow {
        guard case .toggle(let get, let set) = row.kind else {
            return row
        }
        var copy = row
        copy.kind = .toggle(get: get, set: { [weak self] value in
            set(value)
            if !value {
                self?.lastCrashReportDay = nil
            }
            self?.revision += 1
        })
        return copy
    }
}
