/// One moment of something felt. `duration` of zero is a tick; anything longer is a body that sustains under it.
public struct MediaBeat: Sendable, Equatable {
    public let start: Double
    public let duration: Double
    public let intensity: Double
    public let sharpness: Double
    /// Below this strength of the whole cue the beat is dropped rather than quietened, so a gentle setting is one light tick
    /// and not a small copy of a heavy one.
    public let floor: Double

    public init(start: Double = 0, duration: Double = 0, intensity: Double, sharpness: Double, floor: Double = 0) {
        self.start = start
        self.duration = duration
        self.intensity = intensity
        self.sharpness = sharpness
        self.floor = floor
    }

    public var isContinuous: Bool { duration > 0 }

    /// The cue as strong as `strength` says, 0...1, with what is only there to make it heavy left out of a light one.
    public static func scaled(_ beats: [MediaBeat], strength: Double) -> [MediaBeat] {
        guard strength > 0 else { return [] }
        return beats.filter { $0.floor <= strength }.map { beat in
            MediaBeat(
                start: beat.start, duration: beat.duration, intensity: min(1, beat.intensity * strength),
                sharpness: beat.sharpness, floor: beat.floor)
        }
    }
}
