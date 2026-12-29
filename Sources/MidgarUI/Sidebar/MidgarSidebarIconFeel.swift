#if canImport(UIKit) && os(iOS)
import CoreHaptics
import UIKit

/// How the solid icon feels in the hand: a well-made wheel. It clicks from notch to notch, knocks each time a face comes
/// around, purrs when it is fast, and as it runs down the clicks come apart and grow until it drops into its place.
enum MidgarSidebarIconFeel {
    /// How far apart the notches are, in steps: eight to each half turn, one of them the face.
    static let notch = 9.0
    /// The closest two knocks may follow each other and still be felt as two.
    static let closest: TimeInterval = 0.032
    /// How many steps a second feel as fast as it gets.
    static let fastest = 1_000.0

    private static let echo: TimeInterval = 0.075

    /// The finger closes on the icon.
    static let grip = MidgarHapticBeat(at: 0, intensity: 0.45, sharpness: 0.25)

    /// A notch passing by at `speed` steps a second. Slow ones are full and round, fast ones light and crisp.
    static func click(at start: TimeInterval = 0, isFace: Bool, speed: Double) -> MidgarHapticBeat {
        let haste = min(abs(speed) / fastest, 1)
        return isFace
            ? MidgarHapticBeat(at: start, intensity: 0.95 - 0.25 * haste, sharpness: 0.5 + 0.2 * haste)
            : MidgarHapticBeat(at: start, intensity: 0.6 - 0.3 * haste, sharpness: 0.65 + 0.25 * haste)
    }

    /// Everything felt while the icon runs down from `start` to the face at `end` in `seconds`, slowing as
    /// `1 - (1 - share)³`. Written ahead, it falls on time however busy the screen is.
    static func runDown(from start: Double, to end: Double, over seconds: TimeInterval) -> [MidgarHapticBeat] {
        let way = abs(end - start)
        guard way >= 1 else { return [] }
        let moment = { (left: Double) in seconds * (1 - cbrt(left / way)) }
        let lands = moment(min(0.5, way / 2))
        var beats = settling(at: lands, from: way)
        let notches = stride(from: notch, to: way, by: notch).map { left in
            let speed = 3 * way / seconds * pow(left / way, 2 / 3)
            let isFace = left.truncatingRemainder(dividingBy: Double(MidgarSidebarIconTurn.steps)) == 0
            return (isFace: isFace, beat: click(at: moment(left), isFace: isFace, speed: speed))
        }
        for each in notches.filter(\.isFace) + notches.filter({ !$0.isFace })
        where beats.allSatisfy({ abs($0.start - each.beat.start) >= closest }) {
            beats.append(each.beat)
        }
        return beats.sorted { $0.start < $1.start }
    }

    /// The icon drops into its place, the harder the further it came, and gives once more under its own weight.
    private static func settling(at lands: TimeInterval, from way: Double) -> [MidgarHapticBeat] {
        let weight = min(way / Double(MidgarSidebarIconTurn.steps), 1)
        return [
            MidgarHapticBeat(at: lands, intensity: 0.55 + 0.45 * weight, sharpness: 0.35),
            MidgarHapticBeat(at: lands + echo, intensity: 0.15 + 0.2 * weight, sharpness: 0.1),
        ]
    }
}

/// Counts the notches that pass under a finger. The icon has to go a whole notch on, or back, before it clicks again, so a
/// finger trembling on one feels nothing.
struct MidgarSidebarIconRatchet {
    private var notch: Double
    private var angle: Double
    private var time: TimeInterval
    private var clicked = -TimeInterval.infinity
    private var speed = 0.0

    init(at angle: Double, time: TimeInterval) {
        notch = (angle / MidgarSidebarIconFeel.notch).rounded()
        self.angle = angle
        self.time = time
    }

    /// What is felt as the icon comes to `next`. A knock that would fall too close after the last waits for the next move
    /// and then counts all that passed meanwhile, so no face is lost.
    mutating func turn(to next: Double, at now: TimeInterval) -> MidgarHapticBeat? {
        speed = 0.5 * speed + 0.5 * (next - angle) / max(now - time, 0.004)
        (angle, time) = (next, now)
        let reached = next / MidgarSidebarIconFeel.notch
        guard abs(reached - notch) >= 1 else { return nil }
        let last = reached > notch ? reached.rounded(.down) : reached.rounded(.up)
        let perFace = Double(MidgarSidebarIconTurn.steps) / MidgarSidebarIconFeel.notch
        let faces = last > notch
            ? (last / perFace).rounded(.down) - (notch / perFace).rounded(.down)
            : (notch / perFace).rounded(.up) - (last / perFace).rounded(.up)
        guard now - clicked >= MidgarSidebarIconFeel.closest else { return nil }
        (notch, clicked) = (last, now)
        return MidgarSidebarIconFeel.click(isFace: faces > 0, speed: speed)
    }
}

/// Whatever makes the icon felt.
@MainActor
protocol MidgarSidebarIconTouch: AnyObject {
    func prepare()
    /// Plays `beats` in place of what still plays.
    func play(_ beats: [MidgarHapticBeat])
    func stop()
}

/// The Taptic Engine, following the app's haptics switch. A device without one feels nothing.
@MainActor
final class MidgarSidebarIconTaps: MidgarSidebarIconTouch {
    static let shared = MidgarSidebarIconTaps()

    private let driver = MidgarHapticDriver()
    private let canPlay = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    private init() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(leave), name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    @objc private func leave() {
        guard canPlay else { return }
        driver.relinquish()
    }

    func prepare() {
        guard canPlay, MidgarHaptics.shared.isEnabled else { return }
        driver.prepare()
    }

    func play(_ beats: [MidgarHapticBeat]) {
        guard canPlay, MidgarHaptics.shared.isEnabled, !beats.isEmpty else { return }
        driver.play(beats) {}
    }

    func stop() {
        guard canPlay else { return }
        driver.stop()
    }
}
#endif
