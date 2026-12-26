#if canImport(QuartzCore)
import MidgarCore
import QuartzCore

/// A way for the ladybug to go: where it is and which way its head points at every step, in a space whose y grows downwards.
struct BoardRoute: Equatable {
    /// How long the ladybug flies from the send button to the line that says the report arrived.
    static let flightDuration: TimeInterval = 1.5
    /// When it folds its shell again, as a part of the flight.
    static let touchdown = 0.88
    private static let steps = 72

    let points: [CGPoint]
    let angles: [CGFloat]
    let scales: [CGFloat]

    /// A flight that rises from `start`, swings through the air and comes to rest at `end` with its head up. It begins small and lands at `landing` times its own size.
    static func flight(from start: CGPoint, to end: CGPoint, landing: CGFloat = 1) -> BoardRoute {
        let reach = max(90, min(190, hypot(end.x - start.x, end.y - start.y) * 0.55))
        let sway = end.x < start.x ? -1.0 : 1.0
        let isNear = abs(end.x - start.x) < reach
        let first = CGPoint(x: start.x + sway * reach * 0.55, y: start.y - reach)
        let second = CGPoint(x: end.x + (isNear ? -1 : 1) * sway * reach * 0.7, y: end.y - reach * 0.75)
        let times = (0...steps).map { ease(CGFloat($0) / CGFloat(steps)) }
        let points = times.map { time in
            let place = cubic(start, first, second, end, at: time)
            let wobble = 5 * sin(time * .pi * 5) * sin(time * .pi)
            return CGPoint(x: place.x + wobble, y: place.y)
        }
        let angles = headings(points).enumerated().map { index, angle in
            angle * (1 - smooth((times[index] - 0.72) / 0.28))
        }
        let scales = times.map { 0.45 + 0.55 * smooth($0 / 0.3) + (landing - 1) * smooth(($0 - 0.7) / 0.3) }
        return BoardRoute(points: points, angles: angles, scales: scales)
    }

    /// A walk along `path` up to the point where `end` of it is done.
    static func walk(along path: (CGFloat) -> CGPoint, from start: CGFloat, to end: CGFloat) -> BoardRoute {
        let points = (0...steps).map { path(start + (end - start) * CGFloat($0) / CGFloat(steps)) }
        let angles = headings(points).enumerated().map { index, angle in
            angle + 0.05 * sin(CGFloat(index) * 1.1) * (1 - CGFloat(index) / CGFloat(steps))
        }
        return BoardRoute(points: points, angles: angles, scales: points.map { _ in 1 })
    }

    /// The whole way as one animation of a layer's position, rotation and size.
    @MainActor
    func animation(duration: TimeInterval) -> CAAnimation {
        let position = CAKeyframeAnimation(keyPath: "position")
        position.values = points.map { point in
            #if canImport(UIKit)
            NSValue(cgPoint: point)
            #else
            NSValue(point: point)
            #endif
        }
        let rotation = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        rotation.values = angles
        let scale = CAKeyframeAnimation(keyPath: "transform.scale")
        scale.values = scales
        let group = CAAnimationGroup()
        group.preferredFrameRateRange = MidgarFrameRate.motion.range()
        group.animations = [position, rotation, scale]
        group.duration = duration
        return group
    }

    /// Which way the head points on the way from each point to the next, without a jump where the angle passes half a turn.
    private static func headings(_ points: [CGPoint]) -> [CGFloat] {
        var headings: [CGFloat] = []
        for index in points.indices {
            let from = points[max(0, min(index, points.count - 2))]
            let to = points[min(points.count - 1, max(1, index + 1))]
            var angle = atan2(to.y - from.y, to.x - from.x) + .pi / 2
            if let last = headings.last {
                angle += ((last - angle) / (2 * .pi)).rounded() * 2 * .pi
            }
            headings.append(angle)
        }
        return headings
    }

    static func cubic(_ start: CGPoint, _ first: CGPoint, _ second: CGPoint, _ end: CGPoint, at time: CGFloat) -> CGPoint {
        let rest = 1 - time
        let weights = [rest * rest * rest, 3 * rest * rest * time, 3 * rest * time * time, time * time * time]
        let points = [start, first, second, end]
        return zip(weights, points).reduce(.zero) { CGPoint(x: $0.x + $1.0 * $1.1.x, y: $0.y + $1.0 * $1.1.y) }
    }

    private static func ease(_ time: CGFloat) -> CGFloat {
        smooth(time) * 0.75 + time * 0.25
    }

    private static func smooth(_ value: CGFloat) -> CGFloat {
        let time = min(1, max(0, value))
        return time * time * (3 - 2 * time)
    }
}
#endif
