import Foundation
import Testing
import MidgarCore
@testable import MidgarUI

@Suite @MainActor struct UsageCountsModelTests {
    private func model(
        appID: String? = "flaccy",
        catalog: [MidgarSignalCatalog.Entry] = fixtureCatalog,
        switchRow: MidgarSettingsRow = FakeSwitch().row,
        loader: any MidgarPublicStatsLoading = FakeStatsLoader(.neverAnswers),
        crashReportDay: @escaping () -> String? = { nil },
        linksOut: Bool = true
    ) -> MidgarUsageCountsModel {
        MidgarUsageCountsModel(appID: appID, catalog: catalog, switchRow: switchRow, loader: loader, crashReportDay: crashReportDay, linksOut: linksOut)
    }

    private func section(_ id: String, of model: MidgarUsageCountsModel) -> MidgarSettingsSection? {
        model.sections.first { $0.id == "midgar.usageCounts.\(id)" }
    }

    private func eventRows(_ model: MidgarUsageCountsModel) -> [MidgarSettingsRow] {
        model.sections.filter { $0.id.hasPrefix("midgar.usageCounts.events.") }.flatMap(\.rows)
    }

    private func crashTitles(_ model: MidgarUsageCountsModel) -> [String]? {
        section("crashReports", of: model)?.rows.map(\.title)
    }

    @Test func anAppThatSendsCrashReportsSaysWhatOneHoldsAndWhenTheLastLeft() {
        #expect(section("crashReports", of: model(crashReportDay: { "2026-11-20" })) == nil)

        let sending = model(catalog: crashingCatalog)
        #expect(crashTitles(sending) == ["Crash reports"])
        #expect(section("crashReports", of: sending)?.rows.first?.subtitle?.contains("nothing that identifies you") == true)

        let sent = model(catalog: crashingCatalog, crashReportDay: { "2026-11-20" })
        #expect(crashTitles(sent) == ["Crash reports", "Last report sent"])
        #expect(MidgarUsageCountsModel.display(day: "2026-11-20").contains("20"))
        #expect(MidgarUsageCountsModel.display(day: "soon") == "soon")
    }

    @Test func aReportThatLeftSinceTheScreenWasMadeIsThereWhenItOpens() async {
        var day: String?
        let model = model(appID: nil, catalog: crashingCatalog, crashReportDay: { day })
        #expect(crashTitles(model) == ["Crash reports"])

        day = "2026-11-20"
        await model.load()

        #expect(crashTitles(model) == ["Crash reports", "Last report sent"])
    }

    @Test func turningCountsOffForgetsTheLastReportButStillSaysWhatOneHolds() throws {
        let model = model(catalog: crashingCatalog, crashReportDay: { "2026-11-20" })

        let set = try #require(model.sections.first?.toggleSetter())
        set(false)

        #expect(crashTitles(model) == ["Crash reports"])
    }

    private func answering() throws -> FakeStatsLoader {
        FakeStatsLoader(.stats(try decodePublicStats()))
    }

    private func ids(_ model: MidgarUsageCountsModel) -> [String] {
        model.sections.map { String($0.id.trimmingPrefix("midgar.usageCounts.")) }
    }

    @Test func theScreenListsTheSwitchWhatTheAppSendsItsNumbersAndTheLinkInThatOrder() async throws {
        let model = model(loader: try answering())
        await model.load()

        #expect(ids(model) == ["switch", "events.per-period", "events.each", "numbers", "all"])
        #expect(model.sections.map(\.title) == [nil, "Sent at most once a day, once a week and once a month", "Sent every time it happens", "This app's numbers", nil])
        #expect(model.sections.allSatisfy { $0.keepsTitleCase })
    }

    @Test func theCrashReportsComeAfterTheEventsAndBeforeTheNumbers() async throws {
        let model = model(catalog: crashingCatalog, loader: try answering())
        await model.load()

        #expect(ids(model) == ["switch", "events.per-period", "events.each", "crashReports", "numbers", "all"])
    }

    @Test func aScreenThatMustNotLinkOutEndsWithTheNumbers() async throws {
        let model = model(loader: try answering(), linksOut: false)
        await model.load()

        #expect(ids(model) == ["switch", "events.per-period", "events.each", "numbers"])
        #expect(model.sections.flatMap(\.rows).allSatisfy { if case .link = $0.kind { false } else { true } })
    }

    @Test func theNumbersAreLeftOutUntilTheyHaveBeenRead() throws {
        #expect(ids(model(loader: try answering())) == ["switch", "events.per-period", "events.each", "all"])
    }

    @Test func theNumbersSectionIsLeftOutWhenTheFetchFails() async {
        let loader = FakeStatsLoader(.failure(URLError(.timedOut)))
        let model = model(loader: loader)

        await model.load()

        #expect(model.numbers == nil)
        #expect(ids(model) == ["switch", "events.per-period", "events.each", "all"])
    }

    @Test func aFailedFetchIsNotRetriedWhileTheScreenIsOpen() async {
        let loader = FakeStatsLoader(.failure(MidgarPublicStatsError.status(503)))
        let model = model(loader: loader)

        await model.load()
        await model.load()
        await model.load()

        #expect(await loader.requests == 1)
    }

    @Test func aSuccessfulFetchIsNotRepeatedEither() async throws {
        let loader = try answering()
        let model = model(loader: loader)

        await model.load()
        await model.load()

        #expect(await loader.requests == 1)
        #expect(model.numbers?.weekStarting == "2026-10-19")
    }

    @Test func theNumbersSectionIsLeftOutWhenTheAnswerHasNothingForThisApp() async throws {
        let model = model(appID: "psywave", loader: try answering())

        await model.load()

        #expect(model.numbers == nil)
        #expect(!ids(model).contains("numbers"))
    }

    @Test func anAppWithoutASlugAsksForNothingAndShowsNoNumbers() async throws {
        let loader = try answering()
        let model = model(appID: nil, loader: loader)

        await model.load()

        #expect(await loader.requests == 0)
        #expect(!ids(model).contains("numbers"))
    }

    @Test func aLoadThatWasCancelledMayBeTriedAgain() async throws {
        let loader = FakeStatsLoader(.neverAnswers)
        let model = model(loader: loader)

        let first = Task { await model.load() }
        while await loader.requests == 0 { await Task.yield() }
        first.cancel()
        await first.value
        let second = Task { await model.load() }
        while await loader.requests < 2 { await Task.yield() }
        second.cancel()
        await second.value

        #expect(await loader.requests == 2)
        #expect(model.numbers == nil)
    }

    @Test func theNumbersRowsShowTheCountsAndFewerThanTen() async throws {
        let model = model(loader: try answering())
        await model.load()

        let section = try #require(model.sections.first { $0.id == "midgar.usageCounts.numbers" })

        #expect(section.rows.map(\.title) == ["Weekly active installs", "New installs"])
        #expect(section.rows.map(\.detail) == ["12", "fewer than 10"])
        #expect(try #require(section.footer).contains("Finished week starting"))
        #expect(try #require(section.footer).contains("2026"))
    }

    @Test func aHiddenWeekStillShowsBothFiguresAsFewerThanTen() async throws {
        let model = model(appID: "dream-eater", loader: try answering())
        await model.load()

        let section = try #require(model.sections.first { $0.id == "midgar.usageCounts.numbers" })

        #expect(section.rows.map(\.detail) == ["fewer than 10", "fewer than 10"])
    }

    @Test func aWeekWithOnlyOneFigureShowsOneRow() async throws {
        let json = #"{ "apps": { "a": { "weeks": [{ "period": "2026-10-19", "wau": 30 }] } } }"#
        let model = model(appID: "a", loader: FakeStatsLoader(.stats(try decodePublicStats(json))))
        await model.load()

        let section = try #require(model.sections.first { $0.id == "midgar.usageCounts.numbers" })

        #expect(section.rows.map(\.title) == ["Weekly active installs"])
    }

    @Test func theEventsAreTheOnesTheAppMaySendAndNeverTheReservedOnes() {
        let alpha = model(appID: "alpha", loader: FakeStatsLoader(.neverAnswers))
        let beta = model(appID: "beta", loader: FakeStatsLoader(.neverAnswers))
        let nobody = model(appID: nil, loader: FakeStatsLoader(.neverAnswers))

        #expect(alpha.events.map(\.name) == ["fixture.active", "fixture.view", "fixture.alpha"])
        #expect(beta.events.map(\.name) == ["fixture.active", "fixture.view", "fixture.beta"])
        #expect(nobody.events.map(\.name) == ["fixture.active", "fixture.view"])
    }

    @Test func anEventRowGivesItsPurposeAndTheInstallWeekUnderATitleThatSaysHowOftenItIsSent() throws {
        let model = model()
        let active = try #require(section("events.per-period", of: model))
        let view = try #require(section("events.each", of: model))

        #expect(active.title == "Sent at most once a day, once a week and once a month")
        #expect(active.rows.map(\.title) == ["Daily, weekly and monthly active installs."])
        #expect(active.rows.map(\.subtitle) == ["Includes the week this app was installed"])
        #expect(view.title == "Sent every time it happens")
        #expect(view.rows.map(\.title) == ["How often the purchase screen is shown, and from where in the app."])
        #expect(view.rows.map(\.subtitle) == [nil])
        #expect(eventRows(model).allSatisfy { !$0.isInteractive })
    }

    @Test func theEventsRunFromTheRarestSentToTheMostOftenSentInRegistryOrder() {
        let catalog = MidgarSignal.Uniqueness.allCases.flatMap { uniqueness in
            ["b", "a"].map { MidgarSignalCatalog.Entry(name: "\(uniqueness.rawValue).\($0)", purpose: "\(uniqueness.rawValue) \($0)", uniqueness: uniqueness) }
        }
        let model = model(catalog: catalog)

        #expect(eventRows(model).map(\.title) == ["per-period", "lifetime", "monthly", "weekly", "daily", "each"].flatMap { ["\($0) b", "\($0) a"] })
    }

    @Test func everyKindOfFrequencyHasItsOwnWords() {
        let words = MidgarSignal.Uniqueness.allCases.map(MidgarUIStrings.frequency(of:))

        #expect(Set(words).count == MidgarSignal.Uniqueness.allCases.count)
        #expect(MidgarUIStrings.frequency(of: .daily) == "Sent at most once a day")
        #expect(MidgarUIStrings.frequency(of: .weekly) == "Sent at most once a week")
        #expect(MidgarUIStrings.frequency(of: .monthly) == "Sent at most once a month")
        #expect(MidgarUIStrings.frequency(of: .lifetime) == "Sent only the first time it happens")
    }

    @Test func theGeneratedCatalogGivesEveryEventAReadableLineOnceUnderHowOftenItIsSent() {
        let model = MidgarUsageCountsModel(appID: "flaccy", loader: FakeStatsLoader(.neverAnswers))
        let rows = eventRows(model)
        let titles = model.sections.filter { $0.id.hasPrefix("midgar.usageCounts.events.") }.map(\.title)

        #expect(Set(rows.map(\.id)).count == MidgarSignalCatalog.entries(for: "flaccy").count)
        #expect(rows.count == MidgarSignalCatalog.entries(for: "flaccy").count)
        #expect(rows.count > 0)
        #expect(rows.allSatisfy { !$0.title.isEmpty })
        #expect(titles.allSatisfy { $0?.hasPrefix("Sent") == true })
        #expect(section("crashReports", of: model) != nil)
    }

    @Test func theSwitchIsTheUsageCountsSwitch() throws {
        let model = MidgarUsageCountsModel(appID: "flaccy", loader: FakeStatsLoader(.neverAnswers))
        let row = try #require(model.sections.first?.rows.first)

        #expect(row.id == MidgarSettingsRow.usageCounts().id)
        #expect(row.title == MidgarSettingsRow.usageCounts().title)
        guard case .toggle = row.kind else { Issue.record("expected toggle"); return }
        #expect(model.sections.first?.footer == Self.footer("Turning this off stops the app from sending counts and deletes any that are waiting."))
    }

    private static func footer(_ lastLine: String) -> String {
        "Usage counts are counts, not people. Nothing in them identifies your device or you, and small numbers are never shown.\n\n\(lastLine)"
    }

    @Test func flippingTheSwitchSaysRightUnderItWhetherAnythingIsSent() throws {
        let fake = FakeSwitch(isOn: true)
        let model = model(switchRow: fake.row)
        let on = Self.footer("Turning this off stops the app from sending counts and deletes any that are waiting.")
        #expect(model.sections.first?.footer == on)
        #expect(model.isEnabled)

        let set = try #require(model.sections.first?.toggleSetter())
        set(false)

        #expect(!fake.isOn)
        #expect(!model.isEnabled)
        #expect(model.sections.first?.footer == Self.footer("Counts are turned off, so none of these are sent."))
        #expect(eventRows(model).count == 2)
        set(true)
        #expect(fake.isOn)
        #expect(model.sections.first?.footer == on)
    }

    @Test func theLinkOpensAllOfMidgarsNumbers() throws {
        let model = model(loader: FakeStatsLoader(.neverAnswers))
        let row = try #require(model.sections.last?.rows.first)

        #expect(row.title == "All of Midgar's numbers")
        guard case .link(let url) = row.kind else { Issue.record("expected link"); return }
        #expect(url.absoluteString == "https://midgarcorp.cc/open")
    }
}
