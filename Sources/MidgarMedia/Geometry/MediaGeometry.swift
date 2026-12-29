import Foundation

/// A place on a stage, in its points.
public struct MediaPoint: Sendable, Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// A rectangle of a stage, in its points.
public struct MediaRect: Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public static let zero = MediaRect(x: 0, y: 0, width: 0, height: 0)

    public var midX: Double { x + width / 2 }
    public var midY: Double { y + height / 2 }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var isEmpty: Bool { width <= 0 || height <= 0 }

    /// The largest rectangle inside it that is `ratio` times as high as it is wide, in its middle.
    public func fitting(ratio: Double) -> MediaRect {
        guard !isEmpty, ratio > 0 else { return self }
        let isTall = height / width < ratio
        let wide = isTall ? height / ratio : width
        let high = isTall ? height : width * ratio
        return MediaRect(x: midX - wide / 2, y: midY - high / 2, width: wide, height: high)
    }
}

/// How often a moving picture is worth drawing.
public enum MediaPace: Int, Sendable, Comparable {
    /// Nothing moves: once when something changes.
    case still
    /// It moves so slowly that no eye tells sixty frames a second from more.
    case steady
    /// Something fast is happening. As often as the screen can.
    case full

    public static func < (one: MediaPace, other: MediaPace) -> Bool { one.rawValue < other.rawValue }

    /// The frames a second worth drawing at this pace where the fastest gets `most`.
    public func rate(most: Int) -> Int {
        switch self {
        case .full: most
        case .steady: min(most, 60)
        case .still: min(most, 30)
        }
    }

    /// Whether a frame is due `gap` seconds after the last one at `rate` a second, on a display that asks more often than
    /// that. A tick a little early counts, or every second one would be waited for in vain.
    public static func isDue(after gap: Double, rate: Double) -> Bool { gap * max(rate, 1) > 0.75 }

    /// The most frames a second on a device as hot as `heat`. One held in a hand eases off as soon as it is warm.
    public static func cap(_ most: Int, heat: ProcessInfo.ThermalState, savesPower: Bool) -> Int {
        let cooled = switch heat {
        case .nominal: most
        case .fair: 60
        case .serious, .critical: 30
        @unknown default: 60
        }
        return min(most, cooled, savesPower ? 60 : most)
    }
}

/// A value on its way somewhere, swinging as a spring does, exact for any step of time.
public struct MediaSpring: Sendable, Equatable {
    public private(set) var value: Double
    public private(set) var velocity: Double
    public var target: Double
    /// About how long it takes to get there, in seconds, and how little it swings past.
    private let response: Double
    private let damping: Double

    public init(from value: Double, to target: Double, velocity: Double = 0, response: Double = 0.34, damping: Double = 0.88) {
        self.value = value
        self.target = target
        self.velocity = velocity
        self.response = response
        self.damping = min(damping, 0.999)
    }

    public mutating func advance(by seconds: Double) {
        guard seconds > 0 else { return }
        let pace = 2 * Double.pi / response
        let swing = pace * (1 - damping * damping).squareRoot()
        let away = value - target
        let turn = (velocity + damping * pace * away) / swing
        let left = exp(-damping * pace * seconds)
        let (across, along) = (cos(swing * seconds), sin(swing * seconds))
        value = target + left * (away * across + turn * along)
        velocity = left
            * ((turn * swing - damping * pace * away) * across - (away * swing + damping * pace * turn) * along)
    }
}
