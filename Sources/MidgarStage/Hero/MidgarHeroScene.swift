#if canImport(Metal) && canImport(QuartzCore)
import CoreGraphics
import Foundation
import Metal
import MidgarCore
import QuartzCore
import simd

/// What a hero's stage draws: the look's light, its motes and the app's cards, frame by frame from
/// ``MidgarHeroDirector``. The stage calls it on its drawing thread while the view hands it cards, taps and the
/// device's lean from the main thread, so everything it keeps sits behind one lock.
///
/// The renderer is built off the main thread and handed over when it is ready; until then the scene leaves the
/// surface clear, so opening a paywall never waits for a pipeline. The hero's own clock starts with the first
/// frame the renderer draws and carries on where it was when a stage starts over, as after its view left a window
/// and came back.
///
/// Safe to share between threads: every stored value is read and written with `lock` held, and the renderer and
/// the pictures it is handed are themselves safe to share.
public final class MidgarHeroScene: MidgarStageScene, @unchecked Sendable {
    private let lock = NSLock()
    private var state: State
    private let onFirstFrame: @Sendable () -> Void
    private let onFront: @Sendable (Int) -> Void

    /// A turn of the hand the main thread asked for and no frame has dated yet.
    private enum FrontAsked {
        case card(Int)
        case next
    }

    private struct State {
        var look: MidgarHeroLook
        var onDark: Bool
        var placement: MidgarHeroPlacement
        var pixelsPerPoint = 2.0
        var renderer: MidgarHeroRenderer?
        var pictures: [MidgarHeroPicture] = []
        var arrivingPictures: [MidgarHeroPicture]?
        var cardsShownAt: Double?
        var wantsPulse = false
        var wantsCelebration = false
        var pulsedAt: Double?
        var celebratedAt: Double?
        var frontAsked: FrontAsked?
        var turn: MidgarHeroTurn?
        var toldFront: Int?
        var tilt = SIMD2<Float>(0, 0)
        var drawnTilt = SIMD2<Float>(0, 0)
        var tiltMovedAt: Double?
        var energy = 0.0
        /// The music's bands as the app last heard them, and as the light draws them, easing from frame to frame.
        var heardBands: [Float] = []
        var drawnBands: [Float] = []
        var isStill = false
        var savesPower = false
        /// The stage's time at which the hero's own clock read zero.
        var origin: Double?
        var lastTime = 0.0
        var hasDrawn = false
        var clearQueue: MTLCommandQueue?
    }

    /// - Parameters:
    ///   - onFirstFrame: called once, on the drawing thread, after the first frame that showed the hero.
    ///   - onFront: called on the drawing thread whenever another card takes the front, or sets out for it, with
    ///     its place among the cards that hang.
    public init(
        look: MidgarHeroLook, onDark: Bool, placement: MidgarHeroPlacement,
        onFirstFrame: @escaping @Sendable () -> Void = {}, onFront: @escaping @Sendable (Int) -> Void = { _ in }
    ) {
        state = State(look: look, onDark: onDark, placement: placement)
        self.onFirstFrame = onFirstFrame
        self.onFront = onFront
    }

    // MARK: From the main thread

    /// Hands over the renderer once its pipelines are built.
    public func attach(_ renderer: MidgarHeroRenderer) {
        lock.withLock {
            state.renderer = renderer
            state.clearQueue = nil
        }
    }

    /// Hangs the app's cards. They arrive on the next frame, with their entrance.
    public func hang(_ pictures: [MidgarHeroPicture]) {
        lock.withLock { state.arrivingPictures = Array(pictures.prefix(MidgarHeroLook.mostCards)) }
    }

    public func setLook(_ look: MidgarHeroLook, onDark: Bool) {
        lock.withLock {
            state.look = look
            state.onDark = onDark
        }
    }

    public func place(_ placement: MidgarHeroPlacement, pixelsPerPoint: Double) {
        lock.withLock {
            state.placement = placement
            state.pixelsPerPoint = pixelsPerPoint
        }
    }

    /// Sends a soft swell of light out from the cards, as when a plan is chosen.
    public func pulse() {
        lock.withLock { state.wantsPulse = true }
    }

    /// Lights the stage up and throws sparks, as when a purchase goes through.
    public func celebrate() {
        lock.withLock { state.wantsCelebration = true }
    }

    /// Brings the card at `card` among the ones that hang to the front, by the shorter way round.
    public func bring(_ card: Int) {
        lock.withLock { state.frontAsked = .card(card) }
    }

    /// Moves the hand along by one card.
    public func advance() {
        lock.withLock { state.frontAsked = .next }
    }

    /// How the device leans, each axis from -1 to 1.
    public func lean(_ tilt: SIMD2<Float>) {
        lock.withLock { state.tilt = simd_clamp(tilt, SIMD2(-1, -1), SIMD2(1, 1)) }
    }

    /// How lively the light is, from 0 to 1.
    public func setEnergy(_ energy: Double) {
        lock.withLock { state.energy = min(max(energy, 0), 1) }
    }

    /// The music that plays, for a ``MidgarHeroLook/Atmosphere/spectrum`` light: its level becomes the energy, and
    /// the light eases to its bands over the next frames.
    public func listen(_ sound: MidgarHeroSound) {
        lock.withLock {
            state.energy = sound.level
            state.heardBands = sound.bands
        }
    }

    public func setStill(_ isStill: Bool, savesPower: Bool) {
        lock.withLock {
            state.isStill = isStill
            state.savesPower = savesPower
        }
    }

    // MARK: On the drawing thread

    public func draw(_ tick: MidgarStageTick, to drawable: CAMetalDrawable) {
        let drawn: (renderer: MidgarHeroRenderer, frame: MidgarHeroFrame, state: State, isFirst: Bool, newFront: Int?)? = lock.withLock {
            guard let renderer = state.renderer else { return nil }
            let time = heroTime(at: tick.time)
            settle(at: time)
            let isFirst = !state.hasDrawn
            state.hasDrawn = true
            let frame = frame(at: time)
            let newFront = frame.front == state.toldFront ? nil : frame.front
            state.toldFront = frame.front
            return (renderer, frame, state, isFirst, newFront)
        }
        guard let drawn else {
            clear(drawable)
            return
        }
        drawn.renderer.draw(
            drawn.frame, look: drawn.state.look, pictures: drawn.state.pictures, placement: drawn.state.placement,
            onDark: drawn.state.onDark, energy: drawn.state.energy, tilt: drawn.state.drawnTilt,
            pixelsPerPoint: drawn.state.pixelsPerPoint, to: drawable.texture, presenting: drawable
        )
        if drawn.isFirst { onFirstFrame() }
        if let front = drawn.newFront { onFront(front) }
    }

    public func isAtRest(at time: Double) -> Bool {
        pace(at: time) == .rest
    }

    /// The fastest rate while the renderer is on its way, so the hero shows on the first frame after it lands.
    public func pace(at time: Double) -> MidgarStagePace {
        lock.withLock {
            guard state.renderer != nil else { return .full }
            if state.wantsPulse || state.wantsCelebration || state.arrivingPictures != nil || state.frontAsked != nil { return .full }
            return frame(at: heroTime(at: time)).pace
        }
    }

    /// The hero's own clock at the stage's `time`. It starts at the first frame the renderer can draw, never runs
    /// backwards (a display that changes its rate can date a frame before the one it follows), and when the
    /// stage's clock starts over it carries on from where the hero was. Called with the lock held.
    private func heroTime(at time: Double) -> Double {
        guard let origin = state.origin else {
            state.origin = time
            return 0
        }
        if time - origin < state.lastTime - Self.longestStepBack {
            state.origin = time - state.lastTime
        }
        return max(time - (state.origin ?? origin), state.lastTime)
    }

    /// How far back the stage's clock may step between two frames before it counts as a stage that started over.
    private static let longestStepBack = 0.25

    /// Dates what the main thread asked for since the last frame on the hero's own clock. Called with the lock
    /// held.
    private func settle(at time: Double) {
        easeBands(over: time - state.lastTime)
        state.lastTime = time
        if let arriving = state.arrivingPictures {
            state.arrivingPictures = nil
            state.pictures = arriving
            state.cardsShownAt = arriving.isEmpty ? nil : time
            state.turn = nil
            state.toldFront = nil
        }
        if let asked = state.frontAsked {
            state.frontAsked = nil
            state.turn = turn(asked, at: time) ?? state.turn
        }
        if state.wantsPulse {
            state.wantsPulse = false
            state.pulsedAt = time
        }
        if state.wantsCelebration {
            state.wantsCelebration = false
            state.celebratedAt = time
        }
        let moved = simd_distance(state.tilt, state.drawnTilt)
        if moved > Self.leanWorthDrawing {
            state.tiltMovedAt = time
        }
        state.drawnTilt += (state.tilt - state.drawnTilt) * Self.leanFollow
    }

    /// Moves the drawn bands toward the ones last heard, `step` seconds after the frame before, so bands that arrive
    /// a few times a second still flow at the display's rate. Called with the lock held.
    private func easeBands(over step: Double) {
        let heard = state.heardBands
        guard heard != state.drawnBands else { return }
        let share = Float(1 - exp(-max(step, 0) / Self.bandsFollow))
        let count = max(heard.count, state.drawnBands.count)
        var drawn = [Float](repeating: 0, count: count)
        for band in 0..<count {
            let from = band < state.drawnBands.count ? state.drawnBands[band] : 0
            let to = band < heard.count ? heard[band] : 0
            let next = from + (to - from) * share
            drawn[band] = abs(to - next) < Self.bandsSettled ? to : next
        }
        while let last = drawn.last, last == 0, drawn.count > heard.count { drawn.removeLast() }
        state.drawnBands = drawn
    }

    /// How quickly the drawn bands follow the heard ones, as a time constant in seconds.
    private static let bandsFollow = 0.045
    /// How near a drawn band has to come to the heard one to land on it.
    private static let bandsSettled: Float = 0.002

    /// The turn of the hand that answers `asked` at `time`. Called with the lock held.
    private func turn(_ asked: FrontAsked, at time: Double) -> MidgarHeroTurn? {
        let count = state.pictures.count
        switch asked {
        case .card(let card):
            return MidgarHeroDirector.turn(to: card, of: count, at: time, after: state.turn, isStill: state.isStill)
        case .next:
            return MidgarHeroDirector.turn(by: 1, of: count, at: time, after: state.turn, isStill: state.isStill)
        }
    }

    /// The smallest change in the device's lean that is worth the display's fast rate.
    private static let leanWorthDrawing: Float = 0.012
    /// How much of the way to the device's lean the stage moves each frame, which smooths the sensor's noise.
    private static let leanFollow: Float = 0.22

    /// Called with the lock held.
    private func frame(at time: Double) -> MidgarHeroFrame {
        MidgarHeroDirector.frame(
            look: state.look,
            moment: MidgarHeroMoment(
                time: time, cardShapes: state.pictures.map(\.shape), cardsShownAt: state.cardsShownAt,
                pulsedAt: state.pulsedAt, celebratedAt: state.celebratedAt,
                tiltX: Double(state.drawnTilt.x), tiltY: Double(state.drawnTilt.y), tiltMovedAt: state.tiltMovedAt,
                energy: state.energy, spectrum: state.drawnBands, isStill: state.isStill, savesPower: state.savesPower,
                turn: state.turn
            ),
            aspect: state.placement.aspect
        )
    }

    /// Presents a clear frame while the renderer is still being built, so the layer shows nothing instead of
    /// whatever its memory held.
    private func clear(_ drawable: CAMetalDrawable) {
        let waiting: MTLCommandQueue? = lock.withLock {
            if state.clearQueue == nil { state.clearQueue = drawable.texture.device.makeCommandQueue() }
            return state.clearQueue
        }
        guard let queue = waiting else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        guard let buffer = queue.makeCommandBuffer(), let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

}
#endif
