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
/// fades into the sheet around it instead of ending at an edge, and rises through a navigation bar above it to
/// the top of its page (``reachesTop``); the views that hold it must not clip. It opens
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

    /// Whether the light rises through whatever lies above the hero, such as a navigation bar or a close button,
    /// and meets the top edge of the screen or sheet the hero is on, instead of fading out above its own frame and
    /// leaving that strip bare. The hero measures the strip itself. It keeps to its frame where the strip is taller
    /// than ``tallestRise``, since the hero then sits below other content, and where a view in between clips.
    public var reachesTop = true {
        didSet {
            guard reachesTop != oldValue else { return }
            setNeedsLayout()
        }
    }

    /// The tallest strip above a hero that its light rises through: a navigation bar with a large title under the
    /// tallest status bar, with room to spare.
    public static let tallestRise: CGFloat = 200

    /// How lively the light is, from 0 to 1, such as the level of the music that plays.
    public var energy = 0.0 {
        didSet { feed?.scene.setEnergy(energy) }
    }

    /// The music that plays, for a ``MidgarHeroLook/Atmosphere/spectrum`` light. Its level stands in for ``energy``.
    public var sound = MidgarHeroSound.silence {
        didSet {
            guard sound != oldValue else { return }
            feed?.scene.listen(sound)
        }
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
    private var rise: CGFloat?
    private var reportedShortfall: CGFloat?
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

    /// Called whenever another card takes the front of a fanned hand or sets out for it, with the card's id.
    public var onFront: ((String) -> Void)?

    /// The card that is in front or on its way there.
    public var front: String? { feed?.front }

    /// Brings the card with `id` to the front of a fanned hand by the shorter way round. The hand rests there as
    /// long as on any card and then moves along by itself again.
    public func bring(_ id: String) {
        feed?.bring(id)
        holdOnceStill()
    }

    /// Moves a fanned hand along by one card.
    public func advance() {
        feed?.scene.advance()
        holdOnceStill()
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
            let scene = MidgarHeroScene(
                look: look, onDark: true, placement: MidgarHeroPlacement(aspect: 1.7),
                onFirstFrame: {
                    MidgarLog.info("\(label) on screen \(Int((CACurrentMediaTime() - began) * 1000)) ms after it was made", category: .ui)
                },
                onFront: { [weak self] place in
                    Task { @MainActor in self?.feed?.fronted(place) }
                }
            )
            made = (scene, device)
            return scene
        }
        guard stage.isRunning, let made else { return }
        addSubview(stage)
        self.stage = stage
        let feed = MidgarHeroFeed(scene: made.scene, device: made.device, pixelFormat: .bgra8Unorm, label: label)
        feed.onDelivery = { [weak self] arrived in self?.delivered(arrived) }
        feed.onFront = { [weak self] id in self?.onFront?(id) }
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
        let rise = measuredRise()
        if rise != self.rise {
            self.rise = rise
            if let rise { MidgarLog.info("\(label) rises \(Int(rise.rounded())) points to the top of its page", category: .ui) }
        }
        let above = bleed.top + (rise ?? 0)
        let surface = bounds.inset(by: UIEdgeInsets(top: -above, left: -bleed.left, bottom: -bleed.bottom, right: -bleed.right))
        if stage.frame != surface { stage.frame = surface }
        let scale = window?.screen.scale ?? (traitCollection.displayScale > 0 ? traitCollection.displayScale : 2)
        let placement = MidgarHeroPlacement.framed(
            width: Double(bounds.width), height: Double(bounds.height), bleedTop: Double(bleed.top),
            bleedLeft: Double(bleed.left), bleedBottom: Double(bleed.bottom), bleedRight: Double(bleed.right),
            rise: rise.map { Double($0) }
        )
        feed?.scene.place(placement, pixelsPerPoint: Double(scale))
        noteInterfaceTurn()
        holdOnceStill()
    }

    override public func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    /// How many points of page lie above the hero while the page rests at its top, or nil where the light keeps
    /// to the hero's frame. The page is the outermost view of a view controller the hero is inside: a sheet, or
    /// the screen. Scroll views are read as they rest, so the answer does not move with the scrolling.
    private func measuredRise() -> CGFloat? {
        guard reachesTop, window != nil else { return nil }
        var above: CGFloat = 0
        var cut: (above: CGFloat, by: UIView)?
        var page: (above: CGFloat, cut: (above: CGFloat, by: UIView)?)?
        var view: UIView = self
        while let parent = view.superview, !(parent is UIWindow) {
            above += view.frame.minY
            if let scroll = parent as? UIScrollView {
                above += scroll.adjustedContentInset.top
            } else {
                above -= parent.bounds.minY
            }
            if Self.isAViewControllersOwn(parent) { page = (above, cut) }
            if parent.clipsToBounds, above < cut?.above ?? .infinity { cut = (above, parent) }
            view = parent
        }
        guard let page else { return nil }
        guard page.above <= Self.tallestRise else {
            report(page.above, "\(label) keeps to its frame, \(Int(page.above.rounded())) points below the top of its page")
            return nil
        }
        let rise = max(page.above, 0)
        if let cut = page.cut, cut.above < rise - 0.5 {
            report(cut.above, "\(label) cannot rise: \(type(of: cut.by)) clips its light \(Int(cut.above.rounded())) of \(Int(rise.rounded())) points up")
            return nil
        }
        return rise
    }

    /// Whether `view` is the view a view controller shows: the first view or view controller among the responders
    /// after it is a view controller. SwiftUI puts a responder of its own between a hosting view and its controller.
    private static func isAViewControllersOwn(_ view: UIView) -> Bool {
        var next = view.next
        while let responder = next, !(responder is UIView) {
            if responder is UIViewController { return true }
            next = responder.next
        }
        return false
    }

    /// Says once, for each place it happens, why the light does not rise to the top of the page.
    private func report(_ place: CGFloat, _ reason: @autoclosure () -> String) {
        guard reportedShortfall != place else { return }
        reportedShortfall = place
        MidgarLog.notice(reason(), category: .ui)
    }

    // MARK: Settings

    override public func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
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
