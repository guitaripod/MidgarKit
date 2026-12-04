#if os(macOS)
import AppKit
import Metal
import MidgarCore
import QuartzCore

/// ``MidgarHeroView`` on the Mac: the same scene, cards and looks, drawn on a thread of its own from a
/// `CAMetalDisplayLink`. Its light reaches past its bounds by ``bleed``, so the view that holds it must not clip.
///
/// Here the cards lean toward the pointer as it moves over the window. The hero follows the window's appearance,
/// draws one settled picture under Reduce Motion, spends less in Low Power Mode, and stops drawing while its
/// window is covered or it has left one.
@available(macOS 14.0, *)
public final class MidgarHeroView: NSView {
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
            guard !NSEdgeInsetsEqual(bleed, oldValue) else { return }
            needsLayout = true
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

    public static let standardBleed = NSEdgeInsets(top: 28, left: 24, bottom: 44, right: 24)

    private let label: String
    private let canvas = MidgarHeroCanvas()
    private var feed: MidgarHeroFeed?
    private var loop: MidgarStageLoop?
    private var isStill = false
    private var isHeldStill = false
    private var stillHold: Task<Void, Never>?
    private var settings: [(center: NotificationCenter, token: NSObjectProtocol)] = []
    private var pointerArea: (view: NSView, area: NSTrackingArea)?

    /// How long a still hero draws after something changed before it holds its frame again.
    private static let timeToDrawAStill: Duration = .milliseconds(400)
    /// How far the cards lean when the pointer is at the window's edge, of a full lean.
    private static let pointerLean: Float = 0.7

    override public var isFlipped: Bool { true }

    /// - Parameter label: how the hero names itself in the log, where its pacing is reported.
    public init(label: String = "Paywall hero", look: MidgarHeroLook) {
        self.label = label
        self.look = look
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = false
        setAccessibilityElement(false)
        setAccessibilityHidden(true)
        raiseStage()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Whether the hero can draw. Without Metal it stays clear and the caller may show something else.
    public var isRunning: Bool { feed != nil }

    /// How long a celebration is worth watching before the screen that shows it closes. Nil under Reduce Motion,
    /// where the hero does not move.
    public static var celebrationWorthWatching: Duration? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .milliseconds(1000)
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
    }

    /// Moves a fanned hand along by one card.
    public func advance() {
        feed?.scene.advance()
    }

    /// Sends a soft swell of light out from the cards, as when a plan is chosen.
    public func pulse() {
        feed?.scene.pulse()
    }

    /// Lights the stage up and throws sparks, as when a purchase goes through.
    public func celebrate() {
        feed?.scene.celebrate()
    }

    override public func hitTest(_ point: NSPoint) -> NSView? { nil }

    // MARK: The stage

    private func raiseStage() {
        let began = CACurrentMediaTime()
        guard let device = MTLCreateSystemDefaultDevice() else {
            MidgarLog.error("\(label) has no Metal device", category: .ui)
            return
        }
        canvas.metalLayer.device = device
        let label = label
        let scene = MidgarHeroScene(
            look: look, onDark: true, placement: MidgarHeroPlacement(aspect: 1.7),
            onFirstFrame: {
                MidgarLog.info("\(label) on screen \(Int((CACurrentMediaTime() - began) * 1000)) ms after it was made", category: .ui)
            },
            onFront: { [weak self] place in
                Task { @MainActor in self?.feed?.fronted(place) }
            }
        )
        addSubview(canvas)
        let feed = MidgarHeroFeed(scene: scene, device: device, pixelFormat: canvas.metalLayer.pixelFormat, label: label)
        feed.onDelivery = { [weak self] arrived in self?.delivered(arrived) }
        feed.onFront = { [weak self] id in self?.onFront?(id) }
        self.feed = feed
        feed.buildRenderer()
        MidgarLog.info("\(label) made in \(Int((CACurrentMediaTime() - began) * 1000)) ms on the main thread", category: .ui)
    }

    private func delivered(_ arrived: Bool) {
        guard arrived else {
            loop?.setPaused(true)
            return
        }
        holdOnceStill()
    }

    private var isOnDark: Bool {
        switch surface {
        case .automatic: effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) != .aqua
        case .dark: true
        case .light: false
        }
    }

    private func applyLook() {
        feed?.scene.setLook(look, onDark: isOnDark)
        holdOnceStill()
    }

    override public func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyLook()
    }

    // MARK: Layout

    override public func layout() {
        super.layout()
        guard feed != nil, bounds.width > 1, bounds.height > 1 else { return }
        let surface = NSRect(
            x: -bleed.left, y: -bleed.top, width: bounds.width + bleed.left + bleed.right,
            height: bounds.height + bleed.top + bleed.bottom
        )
        if canvas.frame != surface { canvas.frame = surface }
        fitDrawable()
        let placement = MidgarHeroPlacement.framed(
            width: Double(bounds.width), height: Double(bounds.height), bleedTop: Double(bleed.top),
            bleedLeft: Double(bleed.left), bleedBottom: Double(bleed.bottom), bleedRight: Double(bleed.right)
        )
        feed?.scene.place(placement, pixelsPerPoint: Double(pixelsPerPoint))
        holdOnceStill()
    }

    private var pixelsPerPoint: CGFloat { window?.backingScaleFactor ?? 2 }

    private func fitDrawable() {
        let scale = pixelsPerPoint
        canvas.metalLayer.contentsScale = scale
        let size = CGSize(width: max(canvas.bounds.width * scale, 1), height: max(canvas.bounds.height * scale, 1))
        if let loop {
            loop.resize(to: size)
        } else {
            canvas.metalLayer.drawableSize = size
        }
    }

    override public func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    // MARK: The window

    override public func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopListening()
        loop?.stop()
        loop = nil
        guard let window, let feed else { return }
        let fastest = Float(window.screen?.maximumFramesPerSecond ?? 60)
        let loop = MidgarStageLoop(scene: feed.scene, layer: canvas.metalLayer, fastestRate: fastest, label: label)
        self.loop = loop
        fitDrawable()
        loop.start()
        listen(in: window)
        applyLook()
        applySettings()
        #if DEBUG
        feed.rehearseIfAsked()
        #endif
    }

    private func listen(in window: NSWindow) {
        let changed: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.applySettings() }
        }
        let center = NotificationCenter.default, workspace = NSWorkspace.shared.notificationCenter
        settings = [
            (center, center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main, using: changed)),
            (center, center.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main, using: changed)),
            (workspace, workspace.addObserver(
                forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main, using: changed
            )),
        ]
        guard let content = window.contentView else { return }
        let area = NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self
        )
        content.addTrackingArea(area)
        pointerArea = (content, area)
    }

    private func stopListening() {
        settings.forEach { $0.center.removeObserver($0.token) }
        settings = []
        if let pointerArea { pointerArea.view.removeTrackingArea(pointerArea.area) }
        pointerArea = nil
        stillHold?.cancel()
    }

    // MARK: Settings

    /// Reads Reduce Motion, Low Power Mode and whether the window can be seen, and tells the scene and the loop.
    private func applySettings() {
        isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        feed?.scene.setStill(isStill, savesPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        stillHold?.cancel()
        isHeldStill = false
        applyHolding()
        holdOnceStill()
    }

    private func applyHolding() {
        let isCovered = window.map { !$0.occlusionState.contains(.visible) } ?? true
        loop?.setPaused(isOutOfSight || isCovered || isHeldStill)
    }

    /// Under Reduce Motion the hero is one settled picture: the loop draws it and then holds it, and draws again
    /// for a moment whenever the cards, the look or the layout change.
    private func holdOnceStill() {
        guard isStill, !isOutOfSight, loop != nil else { return }
        stillHold?.cancel()
        isHeldStill = false
        applyHolding()
        stillHold = Task { [weak self] in
            try? await Task.sleep(for: Self.timeToDrawAStill)
            guard !Task.isCancelled, let self, isStill else { return }
            isHeldStill = true
            applyHolding()
        }
    }

    // MARK: The pointer

    override public func mouseMoved(with event: NSEvent) {
        guard let window, !isStill else { return }
        let centre = convert(NSPoint(x: bounds.midX, y: bounds.midY), to: nil)
        let reach = max(window.frame.width, window.frame.height) / 2
        guard reach > 1 else { return }
        let toward = SIMD2(
            Float((event.locationInWindow.x - centre.x) / reach), Float((event.locationInWindow.y - centre.y) / reach)
        )
        feed?.scene.lean(toward * Self.pointerLean)
    }

    override public func mouseExited(with event: NSEvent) {
        feed?.scene.lean(SIMD2(0, 0))
    }

    override public func mouseEntered(with event: NSEvent) {}
}

/// The layer the Mac's hero is drawn into: clear wherever the scene draws nothing, in sRGB, so its colours match
/// the ones the rest of the window shows.
@available(macOS 14.0, *)
private final class MidgarHeroCanvas: NSView {
    let metalLayer = CAMetalLayer()

    init() {
        super.init(frame: .zero)
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.framebufferOnly = true
        metalLayer.isOpaque = false
        metalLayer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func makeBackingLayer() -> CALayer { metalLayer }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
#endif
