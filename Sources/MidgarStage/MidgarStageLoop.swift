#if (canImport(UIKit) && !os(watchOS) && !os(visionOS)) || os(macOS)
import Metal
import MidgarCore
import QuartzCore

/// Draws a stage's frames on a thread of its own. A stage is usually on screen while the app builds itself on the
/// main thread, and frames driven from the main thread would miss every one that work takes; here the scene keeps
/// the display's rate whatever the main thread is doing.
///
/// The frames come from a `CAMetalDisplayLink`, which hands each one its drawable and is what holds a ProMotion
/// display at 120. Should it never deliver a frame, the view falls back to a plain display link that asks the
/// layer for its drawables.
///
/// While the scene moves it asks for the display's fastest rate and nothing else, because a range there settles on
/// 80 as soon as anything animates over the layer; a calm scene gets ``calmRate`` and one at rest ``restingRate``
/// (``MidgarStagePace``). A stage that has lost its step with the display is helped back into it
/// (``MidgarStageFooting``). Every stretch logs how evenly its frames arrived (`<label> in flight: ... fps of ... asked, ... late`), which is how a run on a real
/// device is judged.
@available(iOS 17.0, tvOS 17.0, macOS 14.0, *)
final class MidgarStageLoop: NSObject, CAMetalDisplayLinkDelegate, @unchecked Sendable {
    private let scene: MidgarStageScene
    private let layer: CAMetalLayer
    private let fastestRate: Float
    private let label: String
    private var fullSize = CGSize(width: 1, height: 1)
    private var drawnScale: CGFloat = 1
    private let stateLock = NSLock()
    private let layerLock = NSLock()
    private var began: CFTimeInterval?
    private var pace = MidgarStagePace.full
    private var phase = ""
    private var pacing = MidgarStagePacing()
    private var footing = MidgarStageFooting()
    private var drewFirstFrame = false
    private var metalLink: CAMetalDisplayLink?
    #if canImport(UIKit)
    private var plainLink: CADisplayLink?
    #endif
    private var thread: Thread?
    /// Whether the drawing thread has been told to finish, which only that thread reads and writes.
    private var hasEnded = false

    /// The rate asked for while the scene rests: it divides both 60 and 120, and a single 40 is delivered as 30.
    static let restingRate: Float = 30
    /// The rate asked for while the scene only drifts: every display has it, and it divides 120.
    static let calmRate: Float = 60

    init(scene: MidgarStageScene, layer: CAMetalLayer, fastestRate: Float, label: String) {
        self.scene = scene
        self.layer = layer
        self.fastestRate = max(fastestRate, Self.restingRate)
        self.label = label
    }

    // MARK: From the main thread

    func start() {
        guard thread == nil else { return }
        let thread = Thread { [self] in
            let link = CAMetalDisplayLink(metalLayer: layer)
            link.delegate = self
            link.preferredFrameLatency = 2
            link.preferredFrameRateRange = .single(fastestRate)
            link.add(to: .current, forMode: .default)
            stateLock.withLock { metalLink = link }
            while !hasEnded, RunLoop.current.run(mode: .default, before: .distantFuture) {}
        }
        thread.name = "cc.midgarcorp.stage"
        thread.qualityOfService = .userInteractive
        self.thread = thread
        thread.start()
        MidgarLog.info("\(label) started at \(Int(fastestRate)) Hz", category: .ui)
    }

    /// Whether a frame has been drawn yet.
    var hasDrawn: Bool {
        stateLock.withLock { drewFirstFrame }
    }

    #if canImport(UIKit)
    /// Swaps the Metal display link for a plain one, for a display that never handed the first a frame.
    func fallBackToPlainLink() {
        guard let thread else { return }
        perform(#selector(fallBackOnThread), on: thread, with: nil, waitUntilDone: false)
    }
    #endif

    /// Ends the display link on its own thread and has that thread finish. Its run loop never runs out of things to wait for
    /// by itself, and a thread that stays keeps the layer with it, whose three pictures are as large as the screen.
    func stop() {
        guard let thread else { return }
        self.thread = nil
        perform(#selector(endOnThread), on: thread, with: nil, waitUntilDone: false)
    }

    /// Holds the frames while the app is in the background, where Metal work is refused.
    func setPaused(_ paused: Bool) {
        guard let thread else { return }
        perform(#selector(pauseOnThread(_:)), on: thread, with: NSNumber(value: paused), waitUntilDone: false)
    }

    /// Takes the stage's size in the screen's pixels.
    func resize(to size: CGSize) {
        stateLock.withLock {
            fullSize = size
            fitDrawable()
        }
    }

    /// Called with the state lock held.
    private func fitDrawable() {
        let size = CGSize(
            width: max((fullSize.width * drawnScale).rounded(), 1),
            height: max((fullSize.height * drawnScale).rounded(), 1)
        )
        layerLock.withLock { layer.drawableSize = size }
    }

    /// How long the stage has been running at `moment` on the display's clock, at the pace a recording asked for
    /// (`MidgarFilmPace`); zero until the first frame. Called with the state lock held.
    private func stageTime(at moment: CFTimeInterval) -> Double {
        guard let began else { return 0 }
        return MidgarFilmPace.appTime(max(moment - began, 0))
    }

    // MARK: On the drawing thread

    private var askedRate: Float {
        switch pace {
        case .rest: Self.restingRate
        case .calm: min(Self.calmRate, fastestRate)
        case .full: fastestRate
        }
    }

    @objc private func endOnThread() {
        stateLock.withLock {
            MidgarLog.info("\(label) stopped \(stretchName): \(pacing.summary(rate: Double(askedRate)))", category: .ui)
            metalLink?.invalidate()
            metalLink = nil
            #if canImport(UIKit)
            plainLink?.invalidate()
            plainLink = nil
            #endif
        }
        hasEnded = true
    }

    @objc private func pauseOnThread(_ paused: NSNumber) {
        stateLock.withLock {
            metalLink?.isPaused = paused.boolValue
            #if canImport(UIKit)
            plainLink?.isPaused = paused.boolValue
            #endif
            pacing.restart()
            footing.restart()
        }
    }

    #if canImport(UIKit)
    @objc private func fallBackOnThread() {
        stateLock.withLock {
            guard !drewFirstFrame, plainLink == nil else { return }
            metalLink?.invalidate()
            metalLink = nil
            let link = CADisplayLink(target: self, selector: #selector(plainLinkFired(_:)))
            link.preferredFrameRateRange = .single(askedRate)
            link.add(to: .current, forMode: .default)
            plainLink = link
            MidgarLog.notice("\(label) fell back to a plain display link", category: .ui)
        }
    }

    @objc private func plainLinkFired(_ link: CADisplayLink) {
        autoreleasepool {
            guard let drawable = layerLock.withLock({ layer.nextDrawable() }) else { return }
            draw(to: drawable, shownAt: link.targetTimestamp)
        }
    }
    #endif

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        autoreleasepool {
            draw(to: update.drawable, shownAt: update.targetPresentationTimestamp)
        }
    }

    /// Draws the frame that will be on screen at `shownAt`. Each frame is drawn inside a pool of its own, because
    /// nothing else on this thread empties one and a drawable a pool still holds cannot be handed out again.
    private func draw(to drawable: CAMetalDrawable, shownAt: CFTimeInterval) {
        stateLock.withLock {
            if began == nil { began = shownAt }
            let now = stageTime(at: shownAt)
            settlePhase(scene.phase(at: now))
            settleRate(scene.pace(at: now))
            let tick = MidgarStageTick(time: now, shownAt: shownAt, onTimeRun: pacing.onTimeRun, fastestRate: Double(fastestRate))
            scene.draw(tick, to: drawable)
            let scale = min(max(scene.renderScale(at: now), 0.25), 1)
            if scale != drawnScale {
                drawnScale = scale
                fitDrawable()
            }
            pacing.note(timestamp: shownAt, rate: Double(askedRate))
            keepStep(at: shownAt)
            guard !drewFirstFrame else { return }
            drewFirstFrame = true
            MidgarLog.info("\(label) first frame \(drawable.texture.width)x\(drawable.texture.height)", category: .ui)
        }
    }

    /// Touches the layer while the stage is out of step with the display, and logs how long it was. Called with the
    /// state lock held.
    private func keepStep(at shownAt: CFTimeInterval) {
        switch footing.note(timestamp: shownAt, rate: Double(askedRate)) {
        case .nothing: break
        case .touch: touchLayer()
        case .back(let seconds): MidgarLog.info("\(label) was out of step with the display for \(Int(seconds * 1000)) ms", category: .ui)
        }
    }

    /// Changes something on the layer that nobody can see, which has Core Animation look at its drawables again. The
    /// layer belongs to a view, so it is touched on the main thread.
    private func touchLayer() {
        DispatchQueue.main.async { [self] in
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.shadowRadius = layer.shadowRadius == 3 ? 3.5 : 3
            CATransaction.commit()
        }
    }

    /// How the stretch being counted is named in the log: the scene's phase, else its pace.
    private var stretchName: String {
        guard phase.isEmpty else { return phase }
        switch pace {
        case .rest: return "at rest"
        case .calm: return "drifting"
        case .full: return "in flight"
        }
    }

    /// Logs how the stretch that just ended was paced, with its late frames, and starts a new count. Called with
    /// the state lock held.
    private func closeStretch() {
        MidgarLog.info("\(label) \(stretchName): \(pacing.summary(rate: Double(askedRate)))", category: .ui)
        if !pacing.lateDetail.isEmpty {
            MidgarLog.info("\(label) late frames \(stretchName): \(pacing.lateDetail.joined(separator: " "))", category: .ui)
        }
        pacing.restart()
    }

    /// Starts a new count when the scene moves on to another phase. Called with the state lock held.
    private func settlePhase(_ next: String) {
        guard next != phase else { return }
        if drewFirstFrame { closeStretch() }
        phase = next
    }

    /// Moves between the fast rate, the calm one and the resting one as the scene asks. Called with the state lock
    /// held.
    private func settleRate(_ next: MidgarStagePace) {
        guard next != pace else { return }
        closeStretch()
        footing.restart()
        pace = next
        metalLink?.preferredFrameRateRange = .single(askedRate)
        #if canImport(UIKit)
        plainLink?.preferredFrameRateRange = .single(askedRate)
        #endif
    }
}
#endif
