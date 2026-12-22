import Foundation
import Testing
@testable import MidgarCore

/// Collects the friction posted on a notification center. `lock` guards `seen`.
private final class FrictionRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var seen: [(kind: MidgarFriction.Kind?, domain: MidgarSignal.FaultDomain?)] = []
    private var token: (any NSObjectProtocol)?
    private let center: NotificationCenter

    init(center: NotificationCenter = .default) {
        self.center = center
        token = center.addObserver(forName: MidgarFriction.noted, object: nil, queue: nil) { [weak self] notification in
            let entry = (MidgarFriction.kind(of: notification), MidgarFriction.domain(of: notification))
            self?.lock.withLock { self?.seen.append(entry) }
        }
    }

    deinit {
        if let token {
            center.removeObserver(token)
        }
    }

    func contains(_ kind: MidgarFriction.Kind, domain: MidgarSignal.FaultDomain? = nil) -> Bool {
        lock.withLock { seen.contains { $0.kind == kind && $0.domain == domain } }
    }

    var count: Int { lock.withLock { seen.count } }
}

private struct CrashDay: MidgarDiagnosticPayload {
    var crashCount = 1
    var hangCount = 0
    var diskWriteCount = 0
    var cpuExceptionCount = 0
}

@Suite struct FrictionTests {
    @Test func aNoteCarriesItsKindAndDomain() {
        let center = NotificationCenter()
        let recorder = FrictionRecorder(center: center)

        MidgarFriction.note(.failure, domain: .playback, center: center)
        MidgarFriction.note(.crash, center: center)

        #expect(recorder.contains(.failure, domain: .playback))
        #expect(recorder.contains(.crash))
        #expect(recorder.count == 2)
    }

    @Test func aNotificationWithoutAKindIsNotFriction() {
        let notification = Notification(name: MidgarFriction.noted, object: nil, userInfo: [MidgarFriction.kindKey: "weather"])

        #expect(MidgarFriction.kind(of: notification) == nil)
        #expect(MidgarFriction.domain(of: notification) == nil)
    }

    @Test func aFailureThePersonRanIntoIsNotedAsFriction() {
        let recorder = FrictionRecorder()

        MidgarLog.failure(.import, .corrupt, "friction test")

        #expect(recorder.contains(.failure, domain: .import))
    }

    @Test func aFailureNobodySawIsCountedButIsNotFriction() {
        let recorder = FrictionRecorder()

        MidgarLog.failure(.setup, .corrupt, "friction test", felt: false)

        #expect(!recorder.contains(.failure, domain: .setup))
    }

    @Test func aDayWithACrashIsNotedAsFriction() async {
        let harness = SignalsHarness()
        defer { harness.cleanUp() }
        harness.host.enqueue([acceptedReply])
        let signals = harness.makeSignals()
        let recorder = FrictionRecorder()

        await signals.recordDiagnostics(CrashDay())

        #expect(recorder.contains(.crash))
    }
}
