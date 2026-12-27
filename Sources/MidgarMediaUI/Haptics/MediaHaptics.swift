#if os(iOS)
import CoreHaptics
import MidgarCore
import MidgarMedia
import MidgarUI
import UIKit

/// What a composed cue stands for, for a device that cannot play one and an app that has its own way of doing it.
public enum MediaCue: Sendable {
    /// A render sets out.
    case summons
    /// A step of it is here.
    case step
    /// The picture breaks through.
    case landing
    case failure
    /// A finger goes through the light.
    case stir
}

/// Whatever makes a stage felt.
@MainActor
public protocol MediaHapticPlaying: AnyObject {
    /// Plays beats written for one moment on the screen. `heaviest` is when the heaviest of them falls.
    func play(_ beats: [MediaBeat], as cue: MediaCue, heaviest: Double)
}

/// Plays composed cues on the Taptic Engine and follows the app's haptics switch. A device without one gets the system's
/// own knock where it means the same.
@MainActor
public final class MediaHaptics: MediaHapticPlaying {
    public static let shared = MediaHaptics()

    private let driver = MediaHapticDriver()
    private let canCompose = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    private init() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(leave), name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    @objc private func leave() { driver.relinquish() }

    public func play(_ beats: [MediaBeat], as cue: MediaCue, heaviest: Double) {
        guard MidgarHaptics.shared.isEnabled, !beats.isEmpty else { return }
        guard canCompose else { return knock(cue, after: heaviest) }
        driver.play(beats) { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.knock(cue, after: heaviest) } }
        }
    }

    private func knock(_ cue: MediaCue, after delay: Double) {
        let event: MidgarHapticEvent
        switch cue {
        case .summons: event = .impact(.medium)
        case .landing: event = .success
        case .failure: event = .error
        case .step, .stir: return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { MidgarHaptics.shared.play(event) }
    }
}

/// Owns the haptic engine and every call into it, on one serial queue: starting it is a round trip to a daemon that can
/// take tens of milliseconds, and what is felt is felt exactly when the main thread is busiest drawing it. Only that
/// queue ever touches what it holds.
private final class MediaHapticDriver: @unchecked Sendable {
    private let queue = DispatchQueue(label: "midgar.media.haptics", qos: .userInteractive)
    private var engine: CHHapticEngine?
    private var isRunning = false
    private var hasLogged = false
    private var coolsUntil: CFTimeInterval = 0
    private var playing: (any CHHapticPatternPlayer)?

    /// How long a refused start is left alone: each refusal is a slow round trip, and a device in a call refuses every one.
    private static let retryAfter: CFTimeInterval = 5

    func relinquish() {
        queue.async { [self] in
            engine?.stop()
            isRunning = false
        }
    }

    func play(_ beats: [MediaBeat], failed: @escaping @Sendable () -> Void) {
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

    private static func event(_ beat: MediaBeat) -> CHHapticEvent {
        let feel = [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(beat.intensity)),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(beat.sharpness)),
        ]
        guard beat.isContinuous else { return CHHapticEvent(eventType: .hapticTransient, parameters: feel, relativeTime: beat.start) }
        return CHHapticEvent(eventType: .hapticContinuous, parameters: feel, relativeTime: beat.start, duration: beat.duration)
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
        MidgarLog.notice("media haptics unavailable: \(error.localizedDescription)", category: .ui)
    }
}
#endif
