import Foundation
import Testing
@testable import MidgarCore

/// Numbers that are the same in every run, so a failing case can be run again.
private struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}

/// What the signals service does with a batch, `services/signals/src/repeats.ts`: it counts each number once. Around it a network that drops requests, loses answers and lets the service fail before or after it counted. The lock guards every field, which is what makes the unchecked conformance sound.
private final class CountingServer: @unchecked Sendable {
    private let lock = NSLock()
    private let clock: SignalsTestClock
    private var random: SplitMix64
    private var isHealthy = false
    private var seen: Set<String> = []
    private var counted: [String: Int] = [:]

    init(seed: UInt64, clock: SignalsTestClock) {
        random = SplitMix64(seed: seed)
        self.clock = clock
    }

    /// How often each event was counted. An event of a day, week or month carries the one it was counted in.
    var counts: [String: Int] {
        lock.withLock { counted }
    }

    func recover() {
        lock.withLock { isHealthy = true }
    }

    func answer(_ request: CapturedRequest) -> StubReply {
        lock.withLock {
            guard !isHealthy else {
                count(request)
                return acceptedReply
            }
            switch Int.random(in: 0..<100, using: &random) {
            case 0..<25:
                count(request)
                return acceptedReply
            case 25..<45:
                count(request)
                return .failing(Bool.random(using: &random) ? .timedOut : .networkConnectionLost)
            case 45..<55:
                count(request)
                return .json(500, "{}")
            case 55..<65:
                return .failing(.timedOut)
            case 65..<75:
                return .json(503, "{}")
            case 75..<92:
                return .failing(.notConnectedToInternet)
            default:
                return .json(429, "{}", headers: ["Retry-After": "5"])
            }
        }
    }

    private func count(_ request: CapturedRequest) {
        if let number = SignalsHarness.batchNumber(in: request), !seen.insert(number).inserted {
            return
        }
        for event in SignalsHarness.events(in: request) {
            let props = event["props"] as? [String: Any] ?? [:]
            if let index = props["n"] as? Int {
                counted["tap \(index)", default: 0] += 1
            } else if let period = (props["period"] as? String).flatMap(MidgarActivePeriod.init(rawValue:)) {
                counted["\(period.rawValue) \(MidgarSignals.periodKey(period, at: clock.now, calendar: MidgarSignals.activityCalendar))", default: 0] += 1
            }
        }
    }
}

@Suite struct SignalsExactlyOnceTests {
    private static let steps = 60

    /// An app a test ends by letting go of it. Its armed timer keeps the instance alive, so nothing may come due for it by the wall clock: an ended app writes no file and gives up on no request, and on a busy machine the write that follows a change by five seconds landed on top of what its successor had saved.
    private func launch(_ harness: SignalsHarness) -> MidgarSignals {
        harness.makeSignals(policy: .standard.persisting(after: 86_400), timeout: 600)
    }

    /// Sends until nothing waits, with a network and a service that work.
    private func settle(_ harness: SignalsHarness, _ signals: MidgarSignals, _ server: CountingServer) async {
        server.recover()
        for _ in 0..<5 where await signals.pendingCount > 0 {
            harness.clock.advance(by: 3_600)
            await signals.flush()
        }
    }

    @Test(arguments: UInt64(1)...60)
    func everyEventIsCountedOnceWhateverTheNetworkLosesAndHoweverTheAppEnds(seed: UInt64) async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let server = CountingServer(seed: seed, clock: harness.clock)
        harness.host.answer(with: server.answer)
        var random = SplitMix64(seed: seed &* 7_919)
        var signals = launch(harness)
        var recorded = 0
        var gone: Set<String> = []

        for _ in 0..<Self.steps {
            harness.clock.advance(by: TimeInterval.random(in: 0..<20, using: &random))
            switch Int.random(in: 0..<10, using: &random) {
            case 0..<5:
                let count = Int.random(in: 1...4, using: &random)
                await recordTaps(signals, recorded..<recorded + count)
                recorded += count
            case 5..<8:
                await signals.flush()
            case 8:
                await signals.waitForIdle()
                await signals.persistPending()
                signals = launch(harness)
            default:
                await signals.waitForIdle()
                let onDisk = Set(harness.store.load().compactMap { queued -> String? in
                    guard case .int(let index)? = queued.event.props["n"] else { return nil }
                    return "tap \(index)"
                })
                gone.formUnion((0..<recorded).map { "tap \($0)" }.filter { !onDisk.contains($0) && server.counts[$0] == nil })
                signals = launch(harness)
            }
        }
        await settle(harness, signals, server)

        #expect(await signals.pendingCount == 0)
        let expected = Set((0..<recorded).map { "tap \($0)" }).subtracting(gone)
        #expect(server.counts == Dictionary(uniqueKeysWithValues: expected.map { ($0, 1) }))
    }

    @Test(arguments: UInt64(1)...60)
    func anInstallIsActiveOnceADayWeekAndMonthWhateverTheNetworkLosesAndTheDiskRefuses(seed: UInt64) async throws {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        let server = CountingServer(seed: seed, clock: harness.clock)
        harness.host.answer(with: server.answer)
        var random = SplitMix64(seed: seed &* 104_729)
        var signals = launch(harness)

        for _ in 0..<Self.steps * 3 {
            harness.clock.advance(by: 6)
            switch Int.random(in: 0..<12, using: &random) {
            case 0..<3:
                await signals.noteActive()
            case 3..<7:
                await signals.flush()
            case 7..<10:
                harness.clock.advance(by: TimeInterval.random(in: 0..<3_600 * 30, using: &random))
            case 10:
                try harness.disk(refuses: Bool.random(using: &random))
            default:
                await signals.waitForIdle()
                if Bool.random(using: &random) {
                    await signals.persistPending()
                }
                signals = launch(harness)
            }
        }
        try harness.disk(refuses: false)
        await signals.noteActive()
        await settle(harness, signals, server)

        #expect(await signals.pendingCount == 0)
        #expect(server.counts.filter { $0.value > 1 } == [:])
    }
}
