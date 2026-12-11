#if os(macOS)
import AppKit
import Metal
import MidgarCore
import QuartzCore

/// ``MidgarStageView`` on the Mac: any app's ``MidgarStageScene`` drawn on a thread of its own from a
/// `CAMetalDisplayLink` (``MidgarStageLoop``), asked for one rate and no range, resting at 30 when the scene says
/// nothing moves and logging its pacing. It stops drawing while its window is covered, it has left one or the app
/// says it is out of sight, and takes no events: the view that holds it handles the pointer and the keys.
@available(macOS 14.0, *)
public final class MidgarStageMacView: NSView {
    private let label: String
    private let canvas: MidgarStageCanvas
    private var scene: MidgarStageScene?
    private var loop: MidgarStageLoop?
    private var observers: [NSObjectProtocol] = []

    /// True while the stage is in a window but cannot be seen, as when it has scrolled away. It holds its last frame.
    public var isOutOfSight = false {
        didSet {
            guard isOutOfSight != oldValue else { return }
            applyHolding()
        }
    }

    /// The layer the scene draws into, for a host that sets its colour space or extended range.
    public var metalLayer: CAMetalLayer { canvas.metalLayer }

    override public var isFlipped: Bool { true }

    /// - Parameters:
    ///   - label: how the stage names itself in the log, such as "Near-Earth stage".
    ///   - pixelFormat: the layer's pixel format; the scene's pipelines draw into it.
    ///   - isOpaque: false for a scene that leaves pixels clear over what lies behind the view.
    ///   - makeScene: builds the scene from the device and the pixel format.
    public init(
        label: String,
        pixelFormat: MTLPixelFormat = .bgra8Unorm_srgb,
        isOpaque: Bool = true,
        makeScene: (MTLDevice, MTLPixelFormat) throws -> MidgarStageScene
    ) {
        self.label = label
        canvas = MidgarStageCanvas(pixelFormat: pixelFormat, isOpaque: isOpaque)
        super.init(frame: .zero)
        wantsLayer = true
        addSubview(canvas)
        guard let device = MTLCreateSystemDefaultDevice() else {
            MidgarLog.error("\(label) has no Metal device", category: .ui)
            return
        }
        canvas.metalLayer.device = device
        do {
            let began = CACurrentMediaTime()
            scene = try makeScene(device, pixelFormat)
            MidgarLog.info("\(label) scene ready in \(Int((CACurrentMediaTime() - began) * 1000)) ms", category: .ui)
        } catch {
            MidgarLog.error("\(label) could not start: \(error)", category: .ui)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Whether the stage can draw. Without Metal the caller shows something else.
    public var isRunning: Bool { scene != nil }

    override public func hitTest(_ point: NSPoint) -> NSView? { nil }

    // MARK: Layout

    override public func layout() {
        super.layout()
        if canvas.frame != bounds { canvas.frame = bounds }
        fitDrawable()
    }

    override public func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    private func fitDrawable() {
        let scale = window?.backingScaleFactor ?? 2
        canvas.metalLayer.contentsScale = scale
        let size = CGSize(width: max(bounds.width * scale, 1), height: max(bounds.height * scale, 1))
        if let loop {
            loop.resize(to: size)
        } else {
            canvas.metalLayer.drawableSize = size
        }
    }

    // MARK: The window

    override public func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        loop?.stop()
        loop = nil
        guard let window, let scene else { return }
        let fastest = Float(window.screen?.maximumFramesPerSecond ?? 60)
        let loop = MidgarStageLoop(scene: scene, layer: canvas.metalLayer, fastestRate: fastest, label: label)
        self.loop = loop
        fitDrawable()
        loop.start()
        observers = [
            NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.applyHolding() }
            },
        ]
        applyHolding()
    }

    /// Holds the frames while the window is covered or the stage is out of sight.
    private func applyHolding() {
        let isCovered = window.map { !$0.occlusionState.contains(.visible) } ?? true
        loop?.setPaused(isOutOfSight || isCovered)
    }
}

/// The layer a Mac stage is drawn into.
@available(macOS 14.0, *)
private final class MidgarStageCanvas: NSView {
    let metalLayer = CAMetalLayer()

    init(pixelFormat: MTLPixelFormat, isOpaque: Bool) {
        super.init(frame: .zero)
        metalLayer.pixelFormat = pixelFormat
        metalLayer.framebufferOnly = true
        metalLayer.isOpaque = isOpaque
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func makeBackingLayer() -> CALayer { metalLayer }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
#endif
