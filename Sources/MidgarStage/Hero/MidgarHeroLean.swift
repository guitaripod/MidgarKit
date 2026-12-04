#if os(iOS) && canImport(CoreMotion) && !targetEnvironment(macCatalyst)
import CoreMotion
import Foundation
import os
import simd

/// How the device leans away from the way it was held a moment ago, for every hero on screen. One motion manager
/// serves them all, since an app should run only one, and it runs only while a hero listens.
///
/// The lean is measured against a resting pose that follows the device slowly, so a phone held at a new angle
/// comes back to the middle within a couple of seconds and only a movement shows.
@MainActor
final class MidgarHeroLean {
    static let shared = MidgarHeroLean()

    typealias Listener = @Sendable (SIMD2<Float>) -> Void

    private struct Listening {
        var listeners: [ObjectIdentifier: Listener] = [:]
        var rest: SIMD2<Float>?
    }

    private let manager = CMMotionManager()
    private let queue = OperationQueue()
    private let listening = OSAllocatedUnfairLock(initialState: Listening())

    nonisolated static let samplesPerSecond = 30.0
    /// How much of the way to the device's pose the resting pose moves with each sample.
    nonisolated static let restFollow: Float = 0.022
    /// The change in gravity along an axis, of 1 for a quarter turn, that counts as leaning all the way.
    nonisolated static let fullLean: Float = 0.26

    private init() {
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInteractive
    }

    /// Tells `listener` the lean, on a queue of the sensor's own, in the device's upright axes: x to its right
    /// edge and y to its top edge, each from -1 to 1.
    func add(_ owner: AnyObject, listener: @escaping Listener) {
        let key = ObjectIdentifier(owner)
        let isFirst = listening.withLock { state in
            state.listeners[key] = listener
            return state.listeners.count == 1
        }
        guard isFirst, manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1 / Self.samplesPerSecond
        manager.startDeviceMotionUpdates(to: queue, withHandler: Self.sensorHandler(listening))
    }

    /// What the sensor calls on its own queue. Made outside the main actor: a closure written inside one of this
    /// class's methods would be the main actor's, and Swift stops a program that runs such a closure anywhere
    /// else.
    nonisolated private static func sensorHandler(_ listening: OSAllocatedUnfairLock<Listening>) -> CMDeviceMotionHandler {
        { motion, _ in
            guard let gravity = motion?.gravity else { return }
            tell(listening, gravity: SIMD2(Float(gravity.x), Float(gravity.y)))
        }
    }

    func remove(_ owner: AnyObject) {
        let key = ObjectIdentifier(owner)
        let isLast = listening.withLock { state in
            state.listeners[key] = nil
            if state.listeners.isEmpty { state.rest = nil }
            return state.listeners.isEmpty
        }
        if isLast { manager.stopDeviceMotionUpdates() }
    }

    nonisolated private static func tell(_ listening: OSAllocatedUnfairLock<Listening>, gravity: SIMD2<Float>) {
        listening.withLock { state in
            let rest = state.rest ?? gravity
            state.rest = rest + (gravity - rest) * restFollow
            let lean = simd_clamp((gravity - rest) / fullLean, SIMD2(-1, -1), SIMD2(1, 1))
            for listener in state.listeners.values { listener(lean) }
        }
    }

    /// The lean in the screen's axes for an interface turned `quarterTurns` clockwise from upright, given the lean
    /// in the device's own axes.
    nonisolated static func onScreen(_ lean: SIMD2<Float>, quarterTurns: Int) -> SIMD2<Float> {
        switch ((quarterTurns % 4) + 4) % 4 {
        case 1: SIMD2(-lean.y, lean.x)
        case 2: SIMD2(-lean.x, -lean.y)
        case 3: SIMD2(lean.y, -lean.x)
        default: lean
        }
    }
}
#endif
