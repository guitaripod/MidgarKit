import Foundation
import MidgarCore
import Testing
@testable import MidgarCommerce

/// Keeps the review state in memory. `lock` guards `state`.
final class MemoryReviewStorage: MidgarReviewStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var state = MidgarReviewState()

    func load() -> MidgarReviewState { lock.withLock { state } }

    func save(_ state: MidgarReviewState) -> Bool {
        lock.withLock { self.state = state }
        return true
    }

    var saved: MidgarReviewState { lock.withLock { state } }
}

private let day: TimeInterval = 86_400
private let minute: TimeInterval = 60

/// Far enough apart that each visit counts.
private let visitSpacing = TimeInterval(MidgarReviewPolicy.visitGapMinutes + 1) * minute

/// The floors the policy shipped with before visits were counted, kept to test the floor rules themselves.
private let deepFloors = MidgarReviewFloors(daysSinceFirstLaunch: 3, sessions: 5)

/// A policy that has been installed long enough and visited often enough, so each test spoils exactly one rule. The visits come first, spaced so each counts; then time passes until the install is `daysSinceInstall` old.
private struct ReviewRig {
    let storage = MemoryReviewStorage()
    let clock = TestClock()
    let center = NotificationCenter()
    let policy: MidgarReviewPolicy

    init(version: String = "2.0", sessions: Int = 6, daysSinceInstall: Double = 10, floors: MidgarReviewFloors = .standard) {
        let storage = storage
        let clock = clock
        policy = MidgarReviewPolicy(
            storage: storage, appVersion: version, clock: { clock.now }, center: center, floors: floors)
        for index in 0..<sessions {
            if index > 0 {
                clock.advance(visitSpacing)
            }
            policy.beginSession()
        }
        clock.advance(max(0, daysSinceInstall * day - Double(max(0, sessions - 1)) * visitSpacing))
    }
}

@Suite struct ReviewPolicyTests {
    @Test func aPositiveMomentOnAnEstablishedInstallPrompts() {
        let rig = ReviewRig()

        #expect(rig.policy.noteSuccess())
        #expect(rig.policy.evaluate() == .prompt)
        #expect(rig.policy.shouldPrompt())
    }

    @Test func withoutAPositiveMomentNothingPrompts() {
        let rig = ReviewRig()

        #expect(rig.policy.evaluate() == .hold(.noPositiveMoment))
        #expect(rig.policy.shouldPrompt() == false)
    }

    @Test func neverInTheFirstThreeDaysWhenTheFloorsSaySo() {
        let rig = ReviewRig(daysSinceInstall: 2.9, floors: deepFloors)

        #expect(rig.policy.noteSuccess() == false)
        #expect(rig.policy.evaluate() == .hold(.tooSoonAfterInstall))

        rig.clock.advance(0.1 * day)

        #expect(rig.policy.evaluate() == .prompt)
    }

    @Test func neverInTheFirstFiveVisitsWhenTheFloorsSaySo() {
        let rig = ReviewRig(sessions: 5, floors: deepFloors)

        #expect(rig.policy.noteSuccess() == false)
        #expect(rig.policy.evaluate() == .hold(.tooFewSessions))

        rig.clock.advance(visitSpacing)
        rig.policy.beginSession()

        #expect(rig.policy.evaluate() == .prompt)
    }

    @Test func theStandardFloorsAskFromTheFirstReturnOnTheFirstDay() {
        let rig = ReviewRig(sessions: 1, daysSinceInstall: 0)

        #expect(rig.policy.noteSuccess() == false)
        #expect(rig.policy.evaluate() == .hold(.tooFewSessions))

        rig.clock.advance(visitSpacing)
        rig.policy.beginSession()

        #expect(rig.policy.evaluate() == .prompt)
    }

    @Test func comingBackWithinHalfAnHourIsTheSameVisit() {
        let rig = ReviewRig(sessions: 1, daysSinceInstall: 0)
        rig.clock.advance(29 * minute)
        rig.policy.beginSession()

        #expect(rig.storage.saved.sessions == 1)

        rig.policy.noteLeft()
        rig.clock.advance(29 * minute)
        rig.policy.beginSession()

        #expect(rig.storage.saved.sessions == 1)

        rig.policy.noteLeft()
        rig.clock.advance(30 * minute)
        rig.policy.beginSession()

        #expect(rig.storage.saved.sessions == 2)
    }

    @Test func aVisitIsMeasuredFromLeavingNotFromArriving() {
        let rig = ReviewRig(sessions: 1, daysSinceInstall: 0)
        rig.clock.advance(3 * 60 * minute)
        rig.policy.noteLeft()
        rig.clock.advance(10 * minute)
        rig.policy.beginSession()

        #expect(rig.storage.saved.sessions == 1)
    }

    @Test func aClockSetBackCountsAsANewVisit() {
        let rig = ReviewRig(sessions: 1, daysSinceInstall: 2)
        rig.policy.noteLeft()
        let setBack = commerceEpoch.addingTimeInterval(1 * day)
        let relaunched = MidgarReviewPolicy(storage: rig.storage, appVersion: "2.0", clock: { setBack }, center: NotificationCenter())
        relaunched.beginSession()

        #expect(rig.storage.saved.sessions == 2)
    }

    @Test func shallowFloorsKeepTheIntervalBetweenPrompts() {
        let floors = MidgarReviewFloors(daysSinceFirstLaunch: 0, sessions: 1)
        let rig = ReviewRig(version: "2.0", sessions: 2, daysSinceInstall: 0, floors: floors)
        rig.policy.noteSuccess()
        rig.policy.notePrompted()
        let nextVersion = MidgarReviewPolicy(
            storage: rig.storage, appVersion: "2.1", clock: { rig.clock.now }, center: rig.center, floors: floors)
        nextVersion.noteSuccess()

        #expect(nextVersion.evaluate() == .hold(.promptedRecently))
    }

    @Test func theStandardFloorsWaitOutOnlyTheFirstVisit() {
        #expect(MidgarReviewFloors.standard == MidgarReviewFloors(daysSinceFirstLaunch: 0, sessions: 1))
        #expect(ReviewRig().policy.floors == .standard)
    }

    @Test func neverWithin122DaysOfThePreviousPrompt() {
        let rig = ReviewRig(version: "2.0")
        rig.policy.noteSuccess()
        rig.policy.notePrompted()
        let nextVersion = MidgarReviewPolicy(storage: rig.storage, appVersion: "2.1", clock: { rig.clock.now })
        nextVersion.noteSuccess()

        #expect(nextVersion.evaluate() == .hold(.promptedRecently))

        rig.clock.advance(121.9 * day)

        #expect(nextVersion.evaluate() == .hold(.promptedRecently))

        rig.clock.advance(0.1 * day)

        #expect(nextVersion.evaluate() == .prompt)
    }

    @Test func neverOnTheAppVersionThatAlreadyPrompted() {
        let rig = ReviewRig(version: "2.0")
        rig.policy.noteSuccess()
        rig.policy.notePrompted()
        rig.clock.advance(400 * day)
        rig.policy.noteSuccess()

        #expect(rig.policy.evaluate() == .hold(.versionAlreadyPrompted))
    }

    @Test func aNewVersionMayPromptOnceTheIntervalHasPassed() {
        let rig = ReviewRig(version: "2.0")
        rig.policy.noteSuccess()
        rig.policy.notePrompted()
        rig.clock.advance(122 * day)
        let nextVersion = MidgarReviewPolicy(storage: rig.storage, appVersion: "2.1", clock: { rig.clock.now })

        #expect(nextVersion.noteSuccess())
    }

    @Test func notRightAfterAPurchaseFailure() {
        let rig = ReviewRig()
        rig.policy.notePurchaseFailure()
        rig.policy.noteSuccess()

        #expect(rig.policy.evaluate() == .hold(.recentPurchaseTrouble))

        rig.clock.advance(6.9 * day)

        #expect(rig.policy.evaluate() == .hold(.recentPurchaseTrouble))

        rig.clock.advance(0.1 * day)

        #expect(rig.policy.evaluate() == .prompt)
    }

    @Test func notRightAfterARefund() {
        let rig = ReviewRig()
        rig.policy.noteRefund()
        rig.policy.noteSuccess()

        #expect(rig.policy.evaluate() == .hold(.recentPurchaseTrouble))

        rig.clock.advance(7 * day)

        #expect(rig.policy.evaluate() == .prompt)
    }

    @Test func promptingConsumesThePositiveMoment() {
        let rig = ReviewRig()
        rig.policy.noteSuccess()
        rig.policy.notePrompted()

        #expect(rig.policy.evaluate() == .hold(.noPositiveMoment))
    }

    @Test func aPositiveMomentBelongsToTheSessionThatReportedIt() {
        let rig = ReviewRig(daysSinceInstall: 1)
        rig.policy.noteSuccess()
        rig.clock.advance(5 * day)

        let relaunched = MidgarReviewPolicy(storage: rig.storage, appVersion: "2.0", clock: { rig.clock.now })

        #expect(relaunched.evaluate() == .hold(.noPositiveMoment))
    }

    @Test func theFirstLaunchIsRecordedOnceAndSessionsAreCounted() {
        let rig = ReviewRig(sessions: 2, daysSinceInstall: 0)
        let first = rig.storage.saved.firstLaunch

        rig.clock.advance(3 * day)
        let relaunched = MidgarReviewPolicy(storage: rig.storage, appVersion: "2.0", clock: { rig.clock.now })
        relaunched.beginSession()

        #expect(first == commerceEpoch)
        #expect(rig.storage.saved.firstLaunch == first)
        #expect(rig.storage.saved.sessions == 3)
    }

    @Test func notInASessionWhereAPaywallWentUnanswered() {
        let rig = ReviewRig()
        MidgarPaywallMoments.noteShown(placement: .moment, center: rig.center)

        #expect(rig.policy.noteSuccess() == false)
        #expect(rig.policy.evaluate() == .hold(.paywallUnanswered))
    }

    @Test func anUnansweredPaywallHoldsOnlyItsOwnSession() {
        let rig = ReviewRig()
        rig.policy.notePaywallShown()

        let relaunched = MidgarReviewPolicy(storage: rig.storage, appVersion: "2.0", clock: { rig.clock.now }, center: NotificationCenter())

        #expect(relaunched.noteSuccess())
    }

    @Test func aPurchaseAnswersThePaywallAndTheNextMomentPrompts() {
        let rig = ReviewRig()
        rig.policy.noteSuccess()
        rig.center.post(name: MidgarPaywallMoments.shown, object: nil)
        rig.center.post(name: MidgarPaywallMoments.purchased, object: nil)

        #expect(rig.policy.evaluate() == .hold(.noPositiveMoment))
        #expect(rig.policy.noteSuccess())
        #expect(rig.storage.saved.lastPurchase == rig.clock.now)
    }

    @Test func aPayerIsAskedWithoutWaitingOutTheInstallAgeOrSessions() {
        let rig = ReviewRig(sessions: 1, daysSinceInstall: 0)
        rig.policy.notePurchase()

        #expect(rig.policy.noteSuccess())
    }

    @Test func aPayerStillWaitsOutTheIntervalAndTheVersion() {
        let rig = ReviewRig(version: "2.0", sessions: 1, daysSinceInstall: 0)
        rig.policy.notePurchase()
        rig.policy.noteSuccess()
        rig.policy.notePrompted()
        rig.clock.advance(130 * day)

        #expect(rig.policy.noteSuccess() == false)
        #expect(rig.policy.evaluate() == .hold(.versionAlreadyPrompted))
    }

    @Test func aPayerStaysAPayerAfterARelaunch() {
        let rig = ReviewRig(sessions: 0, daysSinceInstall: 0)
        rig.policy.notePurchase()

        let relaunched = MidgarReviewPolicy(storage: rig.storage, appVersion: "2.0", clock: { rig.clock.now }, center: NotificationCenter())
        relaunched.beginSession()

        #expect(relaunched.noteSuccess())
    }

    @Test func aPolicyHearsNothingAfterItIsGone() {
        let center = NotificationCenter()
        let storage = MemoryReviewStorage()
        _ = MidgarReviewPolicy(storage: storage, appVersion: "2.0", center: center)

        center.post(name: MidgarPaywallMoments.purchased, object: nil)

        #expect(storage.saved.lastPurchase == nil)
    }

    @Test func aPaywallSessionTurnsUnansweredUntilAPurchase() {
        let center = NotificationCenter()
        let session = MidgarPaywallSession(center: center)
        #expect(session.isUnanswered == false)

        MidgarPaywallMoments.noteShown(placement: .feature, center: center)
        #expect(session.isUnanswered)

        center.post(name: MidgarPaywallMoments.purchased, object: nil)
        #expect(session.isUnanswered == false)
    }

    @Test func everyRuleSurvivesARelaunchThroughTheFileStorage() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("review-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = TestClock()
        let storage = MidgarReviewFileStorage(appID: "app-test", directory: directory)
        let first = MidgarReviewPolicy(storage: storage, appVersion: "2.0", clock: { clock.now })
        clock.advance(10 * day)
        for _ in 0..<6 {
            first.beginSession()
            clock.advance(visitSpacing)
        }
        first.noteSuccess()
        let askedAt = clock.now
        first.notePrompted()
        first.notePurchaseFailure()
        first.noteRefund()

        let second = MidgarReviewPolicy(storage: MidgarReviewFileStorage(appID: "app-test", directory: directory), appVersion: "2.0", clock: { clock.now })
        let saved = MidgarReviewFileStorage(appID: "app-test", directory: directory).load()

        #expect(saved.sessions == 6)
        #expect(saved.firstLaunch == commerceEpoch)
        #expect(saved.lastPrompt == askedAt)
        #expect(saved.lastPromptedVersion == "2.0")
        #expect(saved.lastPurchaseFailure != nil)
        #expect(saved.lastRefund != nil)
        #expect(saved.lastPurchase == nil)
        second.noteSuccess()
        #expect(second.evaluate() == .hold(.versionAlreadyPrompted))
    }

    @Test func eachAppKeepsItsOwnFile() {
        let directory = URL(fileURLWithPath: "/tmp/reviews", isDirectory: true)

        let one = MidgarReviewFileStorage(appID: "psywave", directory: directory)
        let other = MidgarReviewFileStorage(appID: "pay-day", directory: directory)
        let hostile = MidgarReviewFileStorage(appID: "../escape", directory: directory)

        #expect(one.fileURL.lastPathComponent == "review-psywave.json")
        #expect(other.fileURL.lastPathComponent == "review-pay-day.json")
        #expect(hostile.fileURL.deletingLastPathComponent().path == "/tmp/reviews")
    }

    @Test func aCorruptFileStartsFresh() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("review-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let storage = MidgarReviewFileStorage(appID: "app-test", directory: directory)
        try Data("{not json".utf8).write(to: storage.fileURL)

        #expect(storage.load() == MidgarReviewState())
    }

    @Test func aPeakCarriesAnAskByItself() {
        let rig = ReviewRig()

        #expect(rig.policy.noteMoment(.peak(.awe)) == .prompt)
    }

    @Test func aMinorMomentNeverCarriesAnAsk() {
        let rig = ReviewRig()
        rig.policy.noteMoment(.peak(.awe))

        #expect(rig.policy.noteMoment(.minor(.keep)) == .hold(.momentTooSmall))
        #expect(rig.policy.noteMoment(.minor(.keep)) == .hold(.momentTooSmall))
    }

    @Test func aGoodMomentAloneDoesNotCarryAnAsk() {
        let rig = ReviewRig()

        #expect(rig.policy.noteMoment(.good(.completion)) == .hold(.momentTooSmall))
    }

    @Test func aGoodMomentCarriesAnAskWithAnotherMomentInTheHalfHourBeforeIt() {
        let rig = ReviewRig()
        rig.policy.noteMoment(.minor(.keep))
        rig.clock.advance(29 * minute)

        #expect(rig.policy.noteMoment(.good(.advocacy)) == .prompt)
    }

    @Test func momentumFadesAfterHalfAnHour() {
        let rig = ReviewRig()
        rig.policy.noteMoment(.good(.completion))
        rig.clock.advance(30 * minute)

        #expect(rig.policy.noteMoment(.good(.completion)) == .hold(.momentTooSmall))
    }

    @Test func momentumDoesNotSurviveARelaunch() {
        let rig = ReviewRig()
        rig.policy.noteMoment(.good(.completion))
        let relaunched = MidgarReviewPolicy(storage: rig.storage, appVersion: "2.0", clock: { rig.clock.now }, center: NotificationCenter())

        #expect(relaunched.noteMoment(.good(.completion)) == .hold(.momentTooSmall))
    }

    @Test func momentsBeforeAPurchaseGiveNoMomentum() {
        let rig = ReviewRig()
        rig.policy.noteMoment(.good(.completion))
        rig.policy.notePurchase()

        #expect(rig.policy.noteMoment(.good(.completion)) == .hold(.momentTooSmall))
        #expect(rig.policy.noteMoment(.good(.completion)) == .prompt)
    }

    @Test func noteSuccessIsAPeak() {
        let rig = ReviewRig()

        #expect(rig.policy.noteSuccess())
        #expect(rig.policy.noteMoment(.minor(.keep)) == .hold(.momentTooSmall))
        #expect(rig.policy.noteSuccess())
    }

    @Test func aFailureHoldsAsksForAnHour() {
        let rig = ReviewRig()
        MidgarFriction.note(.failure, domain: .network, center: rig.center)

        #expect(rig.policy.noteMoment(.peak(.awe)) == .hold(.recentFailure))

        rig.clock.advance(59 * minute)

        #expect(rig.policy.evaluate() == .hold(.recentFailure))

        rig.clock.advance(1 * minute)

        #expect(rig.policy.evaluate() == .prompt)
    }

    @Test func aFailureInTheBeatStopsTheAsk() {
        let rig = ReviewRig()

        #expect(rig.policy.noteMoment(.peak(.creation)) == .prompt)

        MidgarFriction.note(.failure, domain: .storage, center: rig.center)

        #expect(rig.policy.evaluate() == .hold(.recentFailure))
    }

    @Test func aFailureWithoutADomainStillHolds() {
        let rig = ReviewRig()
        MidgarFriction.note(.failure, center: rig.center)

        #expect(rig.policy.noteMoment(.peak(.awe)) == .hold(.recentFailure))
    }

    @Test func aFailedPurchaseOrRestoreHoldsAsksForAWeek() {
        for domain in [MidgarSignal.FaultDomain.purchase, .restore] {
            let rig = ReviewRig()
            MidgarFriction.note(.failure, domain: domain, center: rig.center)

            #expect(rig.policy.noteMoment(.peak(.awe)) == .hold(.recentPurchaseTrouble))

            rig.clock.advance(6.9 * day)

            #expect(rig.policy.evaluate() == .hold(.recentPurchaseTrouble))

            rig.clock.advance(0.1 * day)

            #expect(rig.policy.evaluate() == .prompt)
        }
    }

    @Test func aCrashHoldsAsksForAWeekAcrossRelaunches() {
        let rig = ReviewRig()
        MidgarFriction.note(.crash, center: rig.center)
        rig.clock.advance(3 * day)
        let relaunched = MidgarReviewPolicy(storage: rig.storage, appVersion: "2.0", clock: { rig.clock.now }, center: NotificationCenter())

        #expect(relaunched.noteMoment(.peak(.awe)) == .hold(.recentCrash))

        rig.clock.advance(4 * day)

        #expect(relaunched.evaluate() == .prompt)
    }

    @Test func frictionOnAnotherCenterIsNotHeard() {
        let rig = ReviewRig()
        MidgarFriction.note(.crash, center: NotificationCenter())

        #expect(rig.policy.noteMoment(.peak(.awe)) == .prompt)
    }

    @Test func aHeldAskSpendsNothing() {
        let rig = ReviewRig()
        rig.policy.notePaywallShown()
        rig.policy.noteMoment(.peak(.awe))

        #expect(rig.storage.saved.lastPrompt == nil)
        #expect(rig.storage.saved.lastPromptedVersion == nil)
    }

    @Test func decisionsReadPlainlyInTheLog() {
        #expect(MidgarReviewDecision.prompt.description == "ask")
        #expect(MidgarReviewDecision.hold(.recentFailure).description == "held: recentFailure")
    }

    @Test func aStateSavedBeforeFrictionAndVisitsLoadsWithoutThem() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("review-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let storage = MidgarReviewFileStorage(appID: "app-test", directory: directory)
        let older = #"{"firstLaunch":"2026-01-01T00:00:00Z","sessions":7,"lastPrompt":"2026-02-01T00:00:00Z","lastPromptedVersion":"1.0"}"#
        try Data(older.utf8).write(to: storage.fileURL)

        let state = storage.load()

        #expect(state.sessions == 7)
        #expect(state.lastPromptedVersion == "1.0")
        #expect(state.lastFailure == nil)
        #expect(state.lastCrash == nil)
        #expect(state.lastSeen == nil)
    }
}
