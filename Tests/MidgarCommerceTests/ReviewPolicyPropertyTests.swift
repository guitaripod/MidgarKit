import Foundation
import MidgarCore
import Testing
@testable import MidgarCommerce

/// A seeded generator, so a failing walk can be replayed from its seed.
private struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}

/// One install's life as a random walk of visits, moments, friction, paywalls, purchases, relaunches and new versions. The policy runs it; a model written from the rules alone says at every moment whether an ask is allowed, and the two must agree each time.
private struct ReviewWalk {
    private static let minute: TimeInterval = 60
    private static let day: TimeInterval = 86_400

    private var rng: SplitMix64
    private let floors: MidgarReviewFloors
    private let storage = MemoryReviewStorage()
    private let clock = TestClock()
    private var center = NotificationCenter()
    private var version = 1
    private var policy: MidgarReviewPolicy

    private let firstLaunch: Date
    private var visits = 0
    private var lastSeen: Date?
    private var payer = false
    private var paywallOpen = false
    private var processMoments: [Date] = []
    private var failures: [Date] = []
    private var troubles: [Date] = []
    private(set) var asks: [(at: Date, version: Int)] = []
    private(set) var disagreements: [String] = []

    init(seed: UInt64) {
        rng = SplitMix64(state: seed)
        let choices = [MidgarReviewFloors.standard, MidgarReviewFloors(daysSinceFirstLaunch: 3, sessions: 5), MidgarReviewFloors(daysSinceFirstLaunch: 0, sessions: 0)]
        floors = choices[Int(seed % UInt64(choices.count))]
        firstLaunch = clock.now
        policy = Self.makePolicy(storage: storage, clock: clock, center: center, version: 1, floors: floors)
    }

    private static func makePolicy(storage: MemoryReviewStorage, clock: TestClock, center: NotificationCenter, version: Int, floors: MidgarReviewFloors) -> MidgarReviewPolicy {
        MidgarReviewPolicy(storage: storage, appVersion: "\(version).0", clock: { clock.now }, center: center, floors: floors)
    }

    mutating func run(steps: Int) {
        for _ in 0..<steps {
            advanceTime()
            act()
            if storage.saved.sessions != visits {
                disagreements.append("visits: policy \(storage.saved.sessions), model \(visits)")
            }
        }
    }

    /// Moves the clock by seconds, minutes, hours or days, so every window is crossed from both sides.
    private mutating func advanceTime() {
        let seconds: TimeInterval
        switch Int.random(in: 0..<10, using: &rng) {
        case 0..<3:
            seconds = TimeInterval.random(in: 1...120, using: &rng)
        case 3..<6:
            seconds = TimeInterval.random(in: 1...90, using: &rng) * Self.minute
        case 6..<8:
            seconds = TimeInterval.random(in: 1...48, using: &rng) * 3_600
        default:
            seconds = TimeInterval.random(in: 1...150, using: &rng) * Self.day
        }
        clock.advance(seconds)
    }

    private mutating func act() {
        let now = clock.now
        switch Int.random(in: 0..<16, using: &rng) {
        case 0, 1:
            policy.beginSession()
            if !isSameVisit(now) {
                visits += 1
            }
            lastSeen = now
        case 2:
            policy.noteLeft()
            lastSeen = now
        case 3..<8:
            noteMoment(at: now)
        case 8:
            let domain = MidgarSignal.FaultDomain.allCases.randomElement(using: &rng) ?? .network
            MidgarFriction.note(.failure, domain: domain, center: center)
            if domain == .purchase || domain == .restore {
                troubles.append(now)
            } else {
                failures.append(now)
            }
        case 9:
            MidgarFriction.note(.crash, center: center)
            troubles.append(now)
        case 10:
            center.post(name: MidgarPaywallMoments.shown, object: nil)
            paywallOpen = true
        case 11:
            center.post(name: MidgarPaywallMoments.purchased, object: nil)
            paywallOpen = false
            payer = true
            processMoments.removeAll()
        case 12:
            if Bool.random(using: &rng) {
                policy.notePurchaseFailure()
            } else {
                policy.noteRefund()
            }
            troubles.append(now)
        default:
            relaunch()
        }
    }

    /// A new process, sometimes on a new version: in-memory paywall and momentum are gone, the saved state stays.
    private mutating func relaunch() {
        if Int.random(in: 0..<3, using: &rng) == 0 {
            version += 1
        }
        center = NotificationCenter()
        policy = Self.makePolicy(storage: storage, clock: clock, center: center, version: version, floors: floors)
        paywallOpen = false
        processMoments.removeAll()
    }

    private mutating func noteMoment(at now: Date) {
        let kind = MidgarReviewMomentKind.allCases.randomElement(using: &rng) ?? .completion
        let strength = MidgarReviewMomentStrength.allCases.randomElement(using: &rng) ?? .good
        let moment = MidgarReviewMoment(kind, strength)
        let expected = modelAllows(moment, at: now)
        processMoments.append(now)
        lastSeen = now
        let decision = policy.noteMoment(moment)
        if (decision == .prompt) != expected {
            disagreements.append("\(strength) \(kind) at day \(now.timeIntervalSince(firstLaunch) / Self.day): policy \(decision), model \(expected ? "ask" : "hold")")
        }
        if decision == .prompt {
            policy.notePrompted()
            asks.append((now, version))
        }
    }

    /// Every rule, written from its statement rather than from the policy's code.
    private func modelAllows(_ moment: MidgarReviewMoment, at now: Date) -> Bool {
        let momentum = processMoments.contains { (0..<30 * Self.minute).contains(now.timeIntervalSince($0)) }
        let carries = moment.strength == .peak || (moment.strength == .good && momentum)
        let floorsPassed = payer || (visits > floors.sessions && now.timeIntervalSince(firstLaunch) >= TimeInterval(floors.daysSinceFirstLaunch) * Self.day)
        let versionFresh = !asks.contains { $0.version == version }
        let intervalPassed = asks.last.map { now.timeIntervalSince($0.at) >= 122 * Self.day } ?? true
        let noTrouble = !troubles.contains { now.timeIntervalSince($0) < 7 * Self.day }
        let noFailure = !failures.contains { now.timeIntervalSince($0) < 60 * Self.minute }
        return carries && !paywallOpen && floorsPassed && versionFresh && intervalPassed && noTrouble && noFailure
    }

    private func isSameVisit(_ now: Date) -> Bool {
        guard let lastSeen else {
            return false
        }
        return (0..<30 * Self.minute).contains(now.timeIntervalSince(lastSeen))
    }
}

@Suite struct ReviewPolicyPropertyTests {
    private static let seeds: [UInt64] = Array(1...300)

    @Test func thePolicyAsksExactlyWhenEveryRuleAllows() {
        for seed in Self.seeds {
            var walk = ReviewWalk(seed: seed)
            walk.run(steps: 400)
            #expect(walk.disagreements.isEmpty, "seed \(seed): \(walk.disagreements.prefix(3))")
        }
    }

    @Test func noYearEverHoldsMoreThanThreeAsks() {
        var total = 0
        for seed in Self.seeds {
            var walk = ReviewWalk(seed: seed)
            walk.run(steps: 400)
            total += walk.asks.count
            for ask in walk.asks {
                let inYear = walk.asks.filter { (0..<365 * 86_400).contains($0.at.timeIntervalSince(ask.at)) }
                #expect(inYear.count <= 3, "seed \(seed): \(inYear.count) asks in the year from \(ask.at)")
            }
            let versions = walk.asks.map(\.version)
            #expect(Set(versions).count == versions.count, "seed \(seed): a version asked twice")
        }
        #expect(total > Self.seeds.count, "the walks asked only \(total) times, too few to prove anything")
    }
}
