import Foundation
import MidgarCore

/// Why the policy holds a review prompt back. The first reason that applies is reported.
public enum MidgarReviewHold: Sendable, Equatable {
    /// The app has not reported a moment in this session.
    case noPositiveMoment
    /// The latest moment does not carry an ask by itself: a minor one, or a good one with no other moment in the ``MidgarReviewPolicy/momentumMinutes`` before it.
    case momentTooSmall
    /// A paywall came on screen in this session and no purchase followed: someone who just said no to paying is the wrong audience.
    case paywallUnanswered
    /// The app was first launched less than the policy's ``MidgarReviewFloors/daysSinceFirstLaunch`` days ago.
    case tooSoonAfterInstall
    /// The person has not made more than the policy's ``MidgarReviewFloors/sessions`` visits.
    case tooFewSessions
    /// The app version that is running is the one that already prompted.
    case versionAlreadyPrompted
    /// The last prompt was less than ``MidgarReviewPolicy/minimumDaysBetweenPrompts`` days ago.
    case promptedRecently
    /// A purchase failed or was refunded less than ``MidgarReviewPolicy/troubleCooldownDays`` days ago.
    case recentPurchaseTrouble
    /// The app crashed, froze or was ended by the system less than ``MidgarReviewPolicy/troubleCooldownDays`` days ago.
    case recentCrash
    /// The person ran into a failure less than ``MidgarReviewPolicy/failureCooldownMinutes`` minutes ago.
    case recentFailure
}

/// What the policy says about asking for a review right now.
public enum MidgarReviewDecision: Sendable, Equatable, CustomStringConvertible {
    case prompt
    case hold(MidgarReviewHold)

    /// "ask" or "held: <reason>", for the log.
    public var description: String {
        switch self {
        case .prompt:
            return "ask"
        case .hold(let reason):
            return "held: \(reason)"
        }
    }
}

/// How long a customer who has not bought anything must have used the app before the first ask. A purchase waives both.
public struct MidgarReviewFloors: Sendable, Equatable {
    /// Full days since the first launch that must have passed.
    public var daysSinceFirstLaunch: Int
    /// Visits the person must have made more than.
    public var sessions: Int

    public init(daysSinceFirstLaunch: Int, sessions: Int) {
        self.daysSinceFirstLaunch = daysSinceFirstLaunch
        self.sessions = sessions
    }

    /// Never in the first visit, which is where onboarding happens; from the first return on. Coming back is the engagement the ask waits for, and a moment that carries an ask is the rest of it.
    public static let standard = MidgarReviewFloors(
        daysSinceFirstLaunch: MidgarReviewPolicy.minimumDaysSinceFirstLaunch,
        sessions: MidgarReviewPolicy.minimumSessions
    )
}

/// The one review-prompt policy of every Midgar app. It decides when the app may ask StoreKit for a rating; ``MidgarReviewPrompter`` in MidgarCommerceUI does the asking. The rules rest on what is known about how people rate (`docs/review-moments.md` in the monorepo); all must hold:
///
/// - **A moment that carries an ask, reported as its episode ends.** People judge an experience by its best moment and how it ended, so an ask comes right after a peak ends, never in the middle of a task. A ``MidgarReviewMoment`` names what the person feels (awe, creation, mastery, completion, advocacy, discovery, keep) and how much it carries: a peak carries an ask by itself, a good moment only when another moment came in the ``momentumMinutes`` before it, a minor one never. After a purchase only a moment that follows it counts, so a buyer is asked once they have used what they bought.
/// - **No friction that is still felt.** A bad mood from something unrelated lowers the stars people give, so nothing is asked in a session in which a paywall went unanswered, within ``failureCooldownMinutes`` of a failure the person saw (``MidgarFriction``, which `MidgarLog.failure` reports), or within ``troubleCooldownDays`` of a crash or freeze MetricKit reported, a purchase that failed or a refund.
/// - **Past the floors.** By default not in the first visit, unless the customer bought something; an app with longer onboarding raises its ``MidgarReviewFloors``. A visit is a launch or a return after at least ``visitGapMinutes`` away, not a process start, which on a phone that keeps apps in memory can be weeks apart.
/// - **Within the budget.** At least ``minimumDaysBetweenPrompts`` days apart, which keeps the asks inside StoreKit's three a year, and never twice on one app version.
///
/// None of this is about who the person is or what they might say: no question comes before the ask, nobody is routed away from the App Store, no reward is attached, and every app keeps a Rate row in Settings, so anyone can rate whenever they like. Holds wait out a moment, never a person.
///
/// Usage: create the policy once, start a ``MidgarReviewPrompter`` with it at launch, and report each moment through the prompter when its episode ends. Report ``notePurchaseFailure()`` and ``noteRefund()`` where they happen. Paywalls, purchases and friction arrive by themselves on the notification center the policy was given. State is saved after every change, per app.
///
/// StoreKit shows its prompt at most three times in 365 days whatever the app asks, and may show nothing; ``notePrompted()`` records that the app asked and sends `review.ask`, which is all the app can know.
///
/// It is `@unchecked Sendable` because every read and write of its mutable state happens under one lock.
public final class MidgarReviewPolicy: @unchecked Sendable {
    public static let minimumDaysSinceFirstLaunch = 0
    public static let minimumSessions = 1
    /// More than a third of a year, so no 365 days ever hold more than the three asks StoreKit allows.
    public static let minimumDaysBetweenPrompts = 122
    public static let troubleCooldownDays = 7
    public static let failureCooldownMinutes = 60
    public static let momentumMinutes = 30
    public static let visitGapMinutes = 30

    /// The install-age and visit floors this policy holds a non-payer to.
    public let floors: MidgarReviewFloors

    /// Whether this Debug build was launched with `MIDGAR_REVIEW_REHEARSAL` in its environment, which waives the floors, the interval and the version rule so an ask can be watched landing at its moment on a device, where a development build always shows the prompt. Moments, paywalls and friction still hold. Always false in a release build.
    public static var rehearsalRequested: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["MIDGAR_REVIEW_REHEARSAL"] != nil
        #else
        false
        #endif
    }

    private let storage: any MidgarReviewStorage
    private let clock: @Sendable () -> Date
    private let appVersion: String
    private let lock = NSLock()
    private var state: MidgarReviewState
    private var candidate: Candidate?
    private var recentMoments: [Date] = []
    private var paywallUnanswered = false
    private var observers: [any NSObjectProtocol] = []
    private let center: NotificationCenter
    private let rehearses = MidgarReviewPolicy.rehearsalRequested

    /// The latest moment and whether it carries an ask.
    private struct Candidate {
        let moment: MidgarReviewMoment
        let carriesAsk: Bool
    }

    /// - Parameters:
    ///   - storage: Where the state lives. Defaults to a file named for `appID` in Application Support.
    ///   - appVersion: The running app version, compared with the version of the last prompt. Defaults to the main bundle's `CFBundleShortVersionString`.
    ///   - clock: The current date, injectable for tests.
    ///   - center: Where ``MidgarPaywallMoments`` and ``MidgarFriction`` are heard. Tests pass their own.
    ///   - floors: How long a non-payer must have used the app before the first ask. Defaults to ``MidgarReviewFloors/standard``.
    public convenience init(
        appID: String,
        appVersion: String = MidgarReviewPolicy.bundleVersion,
        clock: @escaping @Sendable () -> Date = { Date() },
        center: NotificationCenter = .default,
        floors: MidgarReviewFloors = .standard
    ) {
        self.init(
            storage: MidgarReviewFileStorage(appID: appID), appVersion: appVersion, clock: clock, center: center,
            floors: floors)
    }

    public init(
        storage: any MidgarReviewStorage,
        appVersion: String = MidgarReviewPolicy.bundleVersion,
        clock: @escaping @Sendable () -> Date = { Date() },
        center: NotificationCenter = .default,
        floors: MidgarReviewFloors = .standard
    ) {
        self.floors = floors
        self.storage = storage
        self.appVersion = appVersion
        self.clock = clock
        self.center = center
        var loaded = storage.load()
        if loaded.firstLaunch == nil {
            loaded.firstLaunch = clock()
            storage.save(loaded)
        }
        state = loaded
        observeCommerceAndFriction()
    }

    deinit {
        for observer in observers {
            center.removeObserver(observer)
        }
    }

    /// The main bundle's marketing version, or an empty string outside an app.
    public static var bundleVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    /// Counts a visit: a launch, or a return after at least ``visitGapMinutes`` away. Call it at launch; ``MidgarReviewPrompter`` also calls it each time the app comes back to the front, so calling it more often never counts a visit twice.
    public func beginSession() {
        locked {
            let now = clock()
            if !isSameVisit(now: now) {
                state.sessions += 1
            }
            state.lastSeen = now
            storage.save(state)
        }
    }

    /// Records that the person left the app, the time the next visit is measured from. ``MidgarReviewPrompter`` calls it when the app goes to the background.
    public func noteLeft() {
        locked {
            state.lastSeen = clock()
            storage.save(state)
        }
    }

    /// Records a moment as its episode ends and returns whether to ask for a review now. ``MidgarReviewPrompter`` calls it and does the asking.
    @discardableResult
    public func noteMoment(_ moment: MidgarReviewMoment) -> MidgarReviewDecision {
        locked {
            let now = clock()
            let momentumWindow = TimeInterval(Self.momentumMinutes) * 60
            recentMoments.removeAll { !(0..<momentumWindow).contains(now.timeIntervalSince($0)) }
            candidate = Candidate(moment: moment, carriesAsk: carriesAsk(moment, momentum: !recentMoments.isEmpty))
            recentMoments.append(now)
            state.lastSeen = now
            storage.save(state)
            return decision()
        }
    }

    /// Records the app's best moment and returns whether to ask for a review now: ``noteMoment(_:)`` with a peak completion, for apps that ask StoreKit themselves.
    @discardableResult
    public func noteSuccess() -> Bool {
        noteMoment(.peak(.completion)) == .prompt
    }

    /// The policy's answer right now for the latest moment, with the reason when it holds back. ``MidgarReviewPrompter`` asks again after its beat, so friction that arrived in between still stops the ask.
    public func evaluate() -> MidgarReviewDecision {
        locked { decision() }
    }

    public func shouldPrompt() -> Bool {
        evaluate() == .prompt
    }

    /// Records that the app asked StoreKit for a review and sends `review.ask` with the moment it asked at. Call it right before `requestReview`, and only when the request is made, so a held ask spends nothing.
    public func notePrompted() {
        let asked: MidgarReviewMoment? = locked {
            let moment = candidate?.moment
            state.lastPrompt = clock()
            state.lastPromptedVersion = appVersion
            candidate = nil
            storage.save(state)
            return moment
        }
        if let asked {
            Task { await MidgarSignals.shared?.send(.reviewAsk(moment: asked.kind.signal, strength: asked.signalStrength)) }
        }
    }

    /// Records that a paywall came on screen. Prompts wait for the rest of the session unless a purchase follows. ``MidgarPaywallMoments/noteShown(placement:)`` calls it through the notification center.
    public func notePaywallShown() {
        locked {
            paywallUnanswered = true
        }
    }

    /// Records a purchase: the customer is a payer from now on, the paywall is answered, and only a moment after this one counts. ``MidgarStore`` calls it through the notification center.
    public func notePurchase() {
        locked {
            paywallUnanswered = false
            candidate = nil
            recentMoments.removeAll()
            state.lastPurchase = clock()
            storage.save(state)
        }
    }

    /// Records a purchase that failed. Holds prompts back for ``troubleCooldownDays``.
    public func notePurchaseFailure() {
        locked {
            state.lastPurchaseFailure = clock()
            storage.save(state)
        }
    }

    /// Records a refund. Holds prompts back for ``troubleCooldownDays``.
    public func noteRefund() {
        locked {
            state.lastRefund = clock()
            storage.save(state)
        }
    }

    /// Records friction the person felt: a purchase or restore that failed holds prompts back like ``notePurchaseFailure()``, any other failure for ``failureCooldownMinutes``, and a crash or freeze for ``troubleCooldownDays``. ``MidgarFriction/note(_:domain:center:)`` calls it through the notification center.
    public func noteFriction(_ kind: MidgarFriction.Kind, domain: MidgarSignal.FaultDomain? = nil) {
        locked {
            let now = clock()
            switch kind {
            case .crash:
                state.lastCrash = now
            case .failure where domain == .purchase || domain == .restore:
                state.lastPurchaseFailure = now
            case .failure:
                state.lastFailure = now
            }
            storage.save(state)
        }
    }

    /// Hears ``MidgarPaywallMoments`` and ``MidgarFriction`` on the policy's notification center for as long as the policy lives.
    private func observeCommerceAndFriction() {
        let shown = center.addObserver(forName: MidgarPaywallMoments.shown, object: nil, queue: nil) { [weak self] _ in
            self?.notePaywallShown()
        }
        let purchased = center.addObserver(forName: MidgarPaywallMoments.purchased, object: nil, queue: nil) { [weak self] _ in
            self?.notePurchase()
        }
        let friction = center.addObserver(forName: MidgarFriction.noted, object: nil, queue: nil) { [weak self] notification in
            guard let kind = MidgarFriction.kind(of: notification) else {
                return
            }
            self?.noteFriction(kind, domain: MidgarFriction.domain(of: notification))
        }
        observers = [shown, purchased, friction]
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    /// A peak carries an ask by itself, a good moment only with momentum behind it, a minor one never.
    private func carriesAsk(_ moment: MidgarReviewMoment, momentum: Bool) -> Bool {
        switch moment.strength {
        case .peak:
            return true
        case .good:
            return momentum
        case .minor:
            return false
        }
    }

    /// True while the person was seen less than ``visitGapMinutes`` ago. A clock set back counts as a new visit. Call with the lock held.
    private func isSameVisit(now: Date) -> Bool {
        guard let lastSeen = state.lastSeen else {
            return false
        }
        return (0..<TimeInterval(Self.visitGapMinutes) * 60).contains(now.timeIntervalSince(lastSeen))
    }

    /// The rules in order. Call with the lock held.
    private func decision() -> MidgarReviewDecision {
        let now = clock()
        guard let candidate else {
            return .hold(.noPositiveMoment)
        }
        guard candidate.carriesAsk else {
            return .hold(.momentTooSmall)
        }
        if paywallUnanswered {
            return .hold(.paywallUnanswered)
        }
        if let held = budgetHold(now: now) {
            return .hold(held)
        }
        let trouble = [state.lastPurchaseFailure, state.lastRefund].compactMap { $0 }
        if trouble.contains(where: { isWithin(days: Self.troubleCooldownDays, since: $0, now: now) }) {
            return .hold(.recentPurchaseTrouble)
        }
        if let crash = state.lastCrash, isWithin(days: Self.troubleCooldownDays, since: crash, now: now) {
            return .hold(.recentCrash)
        }
        if let failure = state.lastFailure, now.timeIntervalSince(failure) < TimeInterval(Self.failureCooldownMinutes) * 60 {
            return .hold(.recentFailure)
        }
        return .prompt
    }

    /// The floors, the version rule and the interval, which a rehearsal waives. Call with the lock held.
    private func budgetHold(now: Date) -> MidgarReviewHold? {
        if rehearses {
            return nil
        }
        let isPayer = state.lastPurchase != nil
        if !isPayer, let firstLaunch = state.firstLaunch, isWithin(days: floors.daysSinceFirstLaunch, since: firstLaunch, now: now) {
            return .tooSoonAfterInstall
        }
        if !isPayer, state.sessions <= floors.sessions {
            return .tooFewSessions
        }
        if let version = state.lastPromptedVersion, version == appVersion {
            return .versionAlreadyPrompted
        }
        if let lastPrompt = state.lastPrompt, isWithin(days: Self.minimumDaysBetweenPrompts, since: lastPrompt, now: now) {
            return .promptedRecently
        }
        return nil
    }

    /// True while less than `days` full days have passed since `date`, so 2 days 23 hours is still inside a 3 day window.
    private func isWithin(days: Int, since date: Date, now: Date) -> Bool {
        now.timeIntervalSince(date) < TimeInterval(days) * 86_400
    }
}
