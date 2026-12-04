#if canImport(UIKit) && !os(watchOS) && !os(visionOS)
import Metal
import MidgarCore
import os
import QuartzCore
import UIKit

/// The moving picture at the top of a paywall or an offer: an app's own cards hung in light, drawn with Metal on a
/// thread of its own. Every app uses this one view and tells its hero apart with a ``MidgarHeroLook`` and the
/// cards it hands over.
///
/// The view is clear wherever the hero draws nothing, and its light reaches past its bounds by ``bleed`` so it
/// fades into the sheet around it instead of ending at an edge; the view that holds it must not clip. It opens
/// without waiting for Metal: the renderer and the cards' pictures are made off the main thread and arrive with
/// an entrance. It follows the appearance, leans with the device, draws one settled picture under Reduce Motion,
/// spends less in Low Power Mode, and stops drawing whenever it leaves a window.
@available(iOS 17.0, tvOS 17.0, *)
public final class MidgarHeroView: UIView {
    /// What the hero is drawn over.
    public enum Surface: Sendable {
        /// Dark or light as the view's own appearance says.
        case automatic
        case dark
        case light
    }

    public var look: MidgarHeroLook {
        didSet {
            guard look != oldValue else { return }
            applyLook()
        }
    }

    public var surface = Surface.automatic {
        didSet {
            guard surface != oldValue else { return }
            applyLook()
        }
    }

    /// How far past the view's bounds the light reaches before it has faded away.
    public var bleed = MidgarHeroView.standardBleed {
        didSet {
            guard bleed != oldValue else { return }
            setNeedsLayout()
        }
    }

    /// How lively the light is, from 0 to 1, such as the level of the music that plays.
    public var energy = 0.0 {
        didSet { feed?.scene.setEnergy(energy) }
    }

    /// True while the hero is in a window but cannot be seen, as when it has scrolled away. It holds its last
    /// frame and draws nothing until it is seen again.
    public var isOutOfSight = false {
        didSet {
            guard isOutOfSight != oldValue else { return }
            applySettings()
        }
    }

    public static let standardBleed = UIEdgeInsets(top: 28, left: 24, bottom: 44, right: 24)

    private let label: String
    private var stage: MidgarStageView?
    private var feed: MidgarHeroFeed?
    private var isStill = false
    private var stillHold: Task<Void, Never>?
    private var settings: [NSObjectProtocol] = []
    private let quarterTurns = OSAllocatedUnfairLock(initialState: 0)

    /// How long a still hero draws after something changed before it holds its frame again.
    private static let timeToDrawAStill: Duration = .milliseconds(400)

    /// - Parameter label: how the hero names itself in the log, where its pacing is reported.
    public init(label: String = "Paywall hero", look: MidgarHeroLook) {
        self.label = label
        self.look = look
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        backgroundColor = .clear
        raiseStage()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Whether the hero can draw. Without Metal it stays clear and the caller may show something else.
    public var isRunning: Bool { stage != nil }

    /// How long a celebration is worth watching before the screen that shows it closes. Nil under Reduce Motion,
    /// where the hero does not move.
    public static var celebrationWorthWatching: Duration? {
        UIAccessibility.isReduceMotionEnabled ? nil : .milliseconds(1000)
    }

    /// Hangs the app's pictures. They are uploaded off the main thread and arrive with their entrance; cards with
    /// the ids that hang already are left alone.
    public func show(_ cards: [MidgarHeroCard]) {
        feed?.show(cards)
    }

    /// Sends a soft swell of light out from the cards, as when a plan is chosen.
    public func pulse() {
        feed?.scene.pulse()
    }

    /// Lights the stage up and throws sparks, as when a purchase goes through.
    public func celebrate() {
        feed?.scene.celebrate()
    }

    // MARK: The stage

    private func raiseStage() {
        let began = CACurrentMediaTime()
        let look = look, label = label
        var made: (scene: MidgarHeroScene, device: MTLDevice)?
        let stage = MidgarStageView(label: label, pixelFormat: .bgra8Unorm, isOpaque: false) { device, _ in
            let scene = MidgarHeroScene(look: look, onDark: true, placement: MidgarHeroPlacement(aspect: 1.7)) {
                MidgarLog.info("\(label) on screen \(Int((CACurrentMediaTime() - began) * 1000)) ms after it was made", category: .ui)
            }
            made = (scene, device)
            return scene
        }
        guard stage.isRunning, let made else { return }
        addSubview(stage)
        self.stage = stage
        let feed = MidgarHeroFeed(scene: made.scene, device: made.device, pixelFormat: .bgra8Unorm, label: label)
        feed.onDelivery = { [weak self] arrived in self?.delivered(arrived) }
        self.feed = feed
        feed.buildRenderer()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (hero: MidgarHeroView, _) in hero.applyLook() }
        MidgarLog.info("\(label) made in \(Int((CACurrentMediaTime() - began) * 1000)) ms on the main thread", category: .ui)
    }

    private func delivered(_ arrived: Bool) {
        guard arrived else {
            stage?.setHolding(true)
            return
        }
        holdOnceStill()
    }

    private var isOnDark: Bool {
        switch surface {
        case .automatic: traitCollection.userInterfaceStyle != .light
        case .dark: true
        case .light: false
        }
    }

    private func applyLook() {
        feed?.scene.setLook(look, onDark: isOnDark)
        holdOnceStill()
    }

    // MARK: Layout

    override public func layoutSubviews() {
        super.layoutSubviews()
        guard let stage, bounds.width > 1, bounds.height > 1 else { return }
        let surface = bounds.inset(by: UIEdgeInsets(top: -bleed.top, left: -bleed.left, bottom: -bleed.bottom, right: -bleed.right))
        if stage.frame != surface { stage.frame = surface }
        let scale = window?.screen.scale ?? (traitCollection.displayScale > 0 ? traitCollection.displayScale : 2)
        let placement = MidgarHeroPlacement.framed(
            width: Double(bounds.width), height: Double(bounds.height), bleedTop: Double(bleed.top),
            bleedLeft: Double(bleed.left), bleedBottom: Double(bleed.bottom), bleedRight: Double(bleed.right)
        )
        feed?.scene.place(placement, pixelsPerPoint: Double(scale))
        noteInterfaceTurn()
        holdOnceStill()
    }

    // MARK: Settings

    override public func didMoveToWindow() {
        super.didMoveToWindow()
        settings.forEach(NotificationCenter.default.removeObserver)
        settings = []
        if window != nil {
            let center = NotificationCenter.default
            settings = [
                UIAccessibility.reduceMotionStatusDidChangeNotification, .NSProcessInfoPowerStateDidChange,
            ].map { name in
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.applySettings() }
                }
            }
            applyLook()
        }
        applySettings()
        #if DEBUG
        if window != nil { feed?.rehearseIfAsked() }
        #endif
    }

    /// Reads Reduce Motion and Low Power Mode and tells the scene, and listens to the device's lean only while
    /// the hero may move and can be seen.
    private func applySettings() {
        isStill = UIAccessibility.isReduceMotionEnabled
        let savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        feed?.scene.setStill(isStill, savesPower: savesPower)
        followLean(window != nil && !isOutOfSight && !isStill && !savesPower)
        stillHold?.cancel()
        stage?.setHolding(isOutOfSight)
        holdOnceStill()
    }

    /// Under Reduce Motion the hero is one settled picture: the stage draws it and then holds it, and draws again
    /// for a moment whenever the cards, the look or the layout change.
    private func holdOnceStill() {
        guard isStill, !isOutOfSight, let stage else { return }
        stillHold?.cancel()
        stage.setHolding(false)
        stillHold = Task { [weak self] in
            try? await Task.sleep(for: Self.timeToDrawAStill)
            guard !Task.isCancelled, let self, isStill else { return }
            self.stage?.setHolding(true)
        }
    }

    private func followLean(_ follows: Bool) {
        #if os(iOS) && canImport(CoreMotion) && !targetEnvironment(macCatalyst)
        guard let scene = feed?.scene else { return }
        if follows {
            MidgarHeroLean.shared.add(self) { [quarterTurns] lean in
                scene.lean(MidgarHeroLean.onScreen(lean, quarterTurns: quarterTurns.withLock { $0 }))
            }
        } else {
            MidgarHeroLean.shared.remove(self)
            scene.lean(SIMD2(0, 0))
        }
        #endif
    }

    /// Remembers how the interface is turned on the device, which the lean's sensor does not know.
    private func noteInterfaceTurn() {
        #if os(iOS)
        let turns: Int
        switch window?.windowScene?.interfaceOrientation {
        case .landscapeRight: turns = 1
        case .portraitUpsideDown: turns = 2
        case .landscapeLeft: turns = 3
        default: turns = 0
        }
        quarterTurns.withLock { $0 = turns }
        #endif
    }
}
#endif
