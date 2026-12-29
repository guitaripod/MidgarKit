#if os(iOS)
import CoreHaptics
import MidgarCore
import QuartzCore

/// One knock of the Taptic Engine at a moment of a longer cue, or a hum that lasts.
package struct MidgarHapticBeat: Sendable, Equatable {
    package let start: TimeInterval
    package let intensity: Double
    package let sharpness: Double
    package let duration: TimeInterval?

    package init(at start: TimeInterval, intensity: Double, sharpness: Double, lasting duration: TimeInterval? = nil) {
        self.start = start
        self.intensity = intensity
        self.sharpness = sharpness
        self.duration = duration
    }
}

/// Owns the haptic engine and every call into it, on one serial queue: starting it is a round trip to a daemon that can
/// take tens of milliseconds, and what is felt is felt exactly when the main thread is busiest drawing it. Only that
/// queue ever touches what it holds.
package final class MidgarHapticDriver: @unchecked Sendable {
    private let queue = DispatchQueue(label: "midgar.haptics", qos: .userInteractive)
    private var engine: CHHapticEngine?
    private var isRunning = false
    private var hasLogged = false
    private var coolsUntil: CFTimeInterval = 0
    private var playing: (any CHHapticPatternPlayer)?

    /// How long a refused start is left alone: each refusal is a slow round trip, and a device in a call refuses every one.
    private static let retryAfter: CFTimeInterval = 5

    package init() {}

    /// Wakes the engine for something that is about to be felt.
    package func prepare() {
        queue.async { [self] in _ = start() }
    }

    /// Ends what is playing.
    package func stop() {
        queue.async { [self] in
            try? playing?.stop(atTime: CHHapticTimeImmediate)
            playing = nil
        }
    }

    package func relinquish() {
        queue.async { [self] in
            engine?.stop()
            isRunning = false
        }
    }

    package func play(_ beats: [MidgarHapticBeat], failed: @escaping @Sendable () -> Void) {
        queue.async { [self] in
            guard start(), let engine else { return failed() }
            do {
                let player = try engine.makePlayer(with: CHHapticPattern(events: beats.map(Self.event), parameters: []))
                try? playing?.stop(atTime: CHHapticTimeImmediate)
                playing = player
                try player.start(atTime: CHHapticTimeImmediate)
            } catch {
                isRunning = false
                note(error)
                failed()
            }
        }
    }

    private static func event(_ beat: MidgarHapticBeat) -> CHHapticEvent {
        let feel = [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(beat.intensity)),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(beat.sharpness)),
        ]
        guard let duration = beat.duration else { return CHHapticEvent(eventType: .hapticTransient, parameters: feel, relativeTime: beat.start) }
        return CHHapticEvent(eventType: .hapticContinuous, parameters: feel, relativeTime: beat.start, duration: duration)
    }

    private func start() -> Bool {
        if isRunning, engine != nil { return true }
        guard CACurrentMediaTime() >= coolsUntil else { return false }
        do {
            let engine = try self.engine ?? CHHapticEngine()
            engine.playsHapticsOnly = true
            engine.isAutoShutdownEnabled = true
            engine.stoppedHandler = { [weak self] _ in self?.lost() }
            engine.resetHandler = { [weak self] in self?.lost() }
            try engine.start()
            self.engine = engine
            isRunning = true
            return true
        } catch {
            engine = nil
            isRunning = false
            coolsUntil = CACurrentMediaTime() + Self.retryAfter
            note(error)
            return false
        }
    }

    private func lost() { queue.async { [self] in isRunning = false } }

    /// Said once: a device that cannot start its engine will fail every cue after it too.
    private func note(_ error: any Error) {
        guard !hasLogged else { return }
        hasLogged = true
        MidgarLog.notice("haptics unavailable: \(error.localizedDescription)", category: .ui)
    }
}
#endif
