#if canImport(UIKit) && !os(watchOS) && !os(visionOS)
import Metal
import MidgarCore
import QuartzCore
import UIKit

/// A ring of light: one strand for an owner of the app and one for each friend they brought. A light leaves, goes round, and its return is the next departure.
///
/// The view is clear wherever the ring draws nothing and fades before its own edge. It draws on a thread of its own at the display's rate, one still picture under Reduce Motion, and nothing at all while it cannot be seen. It says nothing to VoiceOver: whoever shows it says the same in words beside it.
@available(iOS 17.0, tvOS 17.0, *)
public final class MidgarRingView: UIView {
    public var look: MidgarRingLook {
        didSet {
            guard look != oldValue else { return }
            scene?.direct { [look] in $0.show(look) }
            drawOnceStill()
        }
    }

    /// True while the ring is in a window but cannot be seen, as when it has scrolled away.
    public var isOutOfSight = false {
        didSet {
            guard isOutOfSight != oldValue else { return }
            applySettings()
        }
    }

    private let role: MidgarRingDirector.Role
    private var stage: MidgarStageView?
    private var scene: MidgarRingScene?
    private var isReady = false
    private var stillHold: Task<Void, Never>?
    private var settings: [NSObjectProtocol] = []

    /// How long a still ring draws after something changed before it holds its picture again.
    private static let timeToDrawAStill: Duration = .milliseconds(400)

    /// - Parameter isAmbient: Slow and frugal, for a ring behind something else. It draws nothing in Low Power Mode.
    public init(label: String = "Ring", look: MidgarRingLook, isAmbient: Bool = false) {
        self.look = look
        role = isAmbient ? .ambient : .page
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        backgroundColor = .clear
        raiseStage(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func raiseStage(_ label: String) {
        var device: MTLDevice?
        let scene = MidgarRingScene(MidgarRingDirector(look, role: role))
        let stage = MidgarStageView(label: label, pixelFormat: .bgra8Unorm, isOpaque: false) { made, _ in
            device = made
            return scene
        }
        guard stage.isRunning, let device else { return }
        stage.setHolding(true)
        addSubview(stage)
        self.stage = stage
        self.scene = scene
        let detail: MidgarRingRenderer.Detail = role == .page ? .page : .ambient
        Task { [weak self] in
            guard let renderer = await MidgarRingRenderer.make(device: device, detail: detail) else { return }
            scene.attach(renderer)
            self?.isReady = true
            self?.applySettings()
        }
    }

    /// Swells once, as when a pass sets out.
    public func pulse() {
        scene?.direct { $0.pulse() }
    }

    /// Lets a finger that moves across `area` turn the ring, and lets the ring run on when it lifts.
    public func turns(under area: UIView) {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(turned(_:)))
        #if !os(tvOS)
        pan.maximumNumberOfTouches = 1
        #endif
        pan.delegate = self
        area.addGestureRecognizer(pan)
    }

    @objc private func turned(_ pan: UIPanGestureRecognizer) {
        let width = Double(max(bounds.width, 1))
        switch pan.state {
        case .began, .changed:
            let laps = Double(pan.translation(in: self).x) / width * Self.lapsAcross
            pan.setTranslation(.zero, in: self)
            scene?.direct { $0.turn(by: laps) }
            drawOnceStill()
        default:
            let speed = Double(pan.velocity(in: self).x) / width * Self.lapsAcross
            scene?.direct { $0.release(at: speed) }
        }
    }

    /// How far a finger that crosses the whole view turns the ring.
    private static let lapsAcross = 0.6

    override public func layoutSubviews() {
        super.layoutSubviews()
        guard let stage, stage.frame != bounds else { return }
        stage.frame = bounds
        drawOnceStill()
    }

    override public func didMoveToWindow() {
        super.didMoveToWindow()
        settings.forEach(NotificationCenter.default.removeObserver)
        settings = []
        if window != nil {
            settings = [UIAccessibility.reduceMotionStatusDidChangeNotification, .NSProcessInfoPowerStateDidChange].map { name in
                NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.applySettings() }
                }
            }
        }
        applySettings()
    }

    /// Whether the ring is one picture: the person asked for less motion, or it is only decoration and the battery is low.
    private var isStill: Bool {
        UIAccessibility.isReduceMotionEnabled || role == .ambient && ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    private func applySettings() {
        let still = isStill
        scene?.direct { $0.setStill(still) }
        stillHold?.cancel()
        stage?.setHolding(isOutOfSight || !isReady)
        drawOnceStill()
    }

    private func drawOnceStill() {
        guard isStill, isReady, !isOutOfSight, let stage else { return }
        stillHold?.cancel()
        stage.setHolding(false)
        stillHold = Task { [weak self] in
            try? await Task.sleep(for: Self.timeToDrawAStill)
            guard !Task.isCancelled, let self, isStill else { return }
            self.stage?.setHolding(true)
        }
    }

    #if DEBUG
    /// How many pictures the ring has drawn, for tests.
    package var pictures: Int { scene?.pictures ?? 0 }
    #endif
}

@available(iOS 17.0, tvOS 17.0, *)
extension MidgarRingView: UIGestureRecognizerDelegate {
    /// The ring turns sideways only, so a page that scrolls keeps its own drags.
    override public func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard let pan = gesture as? UIPanGestureRecognizer else { return super.gestureRecognizerShouldBegin(gesture) }
        let speed = pan.velocity(in: self)
        return abs(speed.x) > abs(speed.y)
    }
}
#elseif os(macOS)
import AppKit
import Metal
import MidgarCore
import QuartzCore

/// ``MidgarRingView`` on the Mac: one strand for an owner of the app and one for each friend they brought. A drag across it turns it. It draws one still picture under Reduce Motion and nothing while its window is covered.
@available(macOS 14.0, *)
public final class MidgarRingView: NSView {
    public var look: MidgarRingLook {
        didSet {
            guard look != oldValue else { return }
            scene.direct { [look] in $0.show(look) }
            settle()
        }
    }

    private let scene: MidgarRingScene
    private let role: MidgarRingDirector.Role
    private var stage: MidgarStageMacView?
    private var isReady = false
    private var stillHold: Task<Void, Never>?
    private var observer: NSObjectProtocol?

    private static let timeToDrawAStill: Duration = .milliseconds(400)
    private static let lapsAcross = 0.6

    public init(label: String = "Ring", look: MidgarRingLook, isAmbient: Bool = false) {
        self.look = look
        role = isAmbient ? .ambient : .page
        scene = MidgarRingScene(MidgarRingDirector(look, role: role))
        super.init(frame: .zero)
        wantsLayer = true
        setAccessibilityElement(false)
        raiseStage(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override public var isFlipped: Bool { true }

    private func raiseStage(_ label: String) {
        var device: MTLDevice?
        let stage = MidgarStageMacView(label: label, pixelFormat: .bgra8Unorm, isOpaque: false) { [scene] made, _ in
            device = made
            return scene
        }
        guard stage.isRunning, let device else { return }
        stage.isOutOfSight = true
        addSubview(stage)
        self.stage = stage
        let detail: MidgarRingRenderer.Detail = role == .page ? .page : .ambient
        Task { [weak self, scene] in
            guard let renderer = await MidgarRingRenderer.make(device: device, detail: detail) else { return }
            scene.attach(renderer)
            self?.isReady = true
            self?.settle()
        }
    }

    /// Swells once, as when a pass sets out.
    public func pulse() {
        scene.direct { $0.pulse() }
    }

    override public func mouseDragged(with event: NSEvent) {
        let laps = Double(event.deltaX) / Double(max(bounds.width, 1)) * Self.lapsAcross
        scene.direct { $0.turn(by: laps) }
        lastSpeed = event.deltaX == 0 ? 0 : laps * Self.dragsASecond
        settle()
    }

    override public func mouseUp(with event: NSEvent) {
        let speed = lastSpeed
        lastSpeed = 0
        scene.direct { $0.release(at: speed) }
    }

    private var lastSpeed = 0.0
    /// About how often a drag reports, which turns its last step into a speed.
    private static let dragsASecond = 60.0

    override public func layout() {
        super.layout()
        guard let stage, stage.frame != bounds else { return }
        stage.frame = bounds
        settle()
    }

    override public func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observer.map(NSWorkspace.shared.notificationCenter.removeObserver)
        observer = window.map { _ in
            NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.settle() }
            }
        }
        settle()
    }

    private var isStill: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || role == .ambient && ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    /// Draws, and under Reduce Motion holds the picture once it is drawn.
    private func settle() {
        let still = isStill
        scene.direct { $0.setStill(still) }
        stillHold?.cancel()
        stage?.isOutOfSight = !isReady
        guard still, isReady else { return }
        stillHold = Task { [weak self] in
            try? await Task.sleep(for: Self.timeToDrawAStill)
            guard !Task.isCancelled, let self, isStill else { return }
            self.stage?.isOutOfSight = true
        }
    }
}
#endif

#if canImport(Metal) && canImport(QuartzCore)
import Metal
import MidgarCore

extension MidgarRingRenderer {
    /// Builds a renderer away from the caller's thread, since compiling its pipelines takes a while the first time.
    static func make(device: MTLDevice, pixelFormat: MTLPixelFormat = .bgra8Unorm, detail: Detail) async -> MidgarRingRenderer? {
        await Task.detached(priority: .userInitiated) {
            do {
                return try MidgarRingRenderer(device: device, pixelFormat: pixelFormat, detail: detail)
            } catch {
                MidgarLog.error("The ring could not be built: \(error)", category: .ui)
                return nil
            }
        }.value
    }
}
#endif
