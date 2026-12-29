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

    private let driver = MidgarHapticDriver()
    private let canCompose = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    private init() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(leave), name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    @objc private func leave() { driver.relinquish() }

    public func play(_ beats: [MediaBeat], as cue: MediaCue, heaviest: Double) {
        guard MidgarHaptics.shared.isEnabled, !beats.isEmpty else { return }
        guard canCompose else { return knock(cue, after: heaviest) }
        driver.play(beats.map(MidgarHapticBeat.init)) { [weak self] in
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

private extension MidgarHapticBeat {
    init(_ beat: MediaBeat) {
        self.init(at: beat.start, intensity: beat.intensity, sharpness: beat.sharpness, lasting: beat.isContinuous ? beat.duration : nil)
    }
}
#endif
