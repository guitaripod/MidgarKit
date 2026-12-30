#if canImport(UIKit) && !os(watchOS) && !os(visionOS)
import Metal
import MidgarCore
import QuartzCore
import UIKit

/// A Metal surface whose frames are drawn off the main thread at the display's fastest rate: a `CAMetalLayer`
/// driven by a `CAMetalDisplayLink` on a thread of its own, asked for one rate and no range, so a ProMotion display
/// holds 120 while the app builds itself underneath. The app's ``MidgarStageScene`` draws each frame.
///
/// The view sizes its drawable from the screen's scale, pauses in the background, falls back to a plain display
/// link when the Metal one never delivers a frame, keeps its layer at life speed inside a window a recording has
/// slowed (`MidgarFilmPace`), and logs how evenly its frames arrived. Anything faded over it should use
/// ``UIKit/UIView/fadeAtFullRate(to:over:completion:)``: a `UIView.animate` names no rate and drags the display to
/// 80 while it runs.
@available(iOS 17.0, tvOS 17.0, *)
public final class MidgarStageView: UIView {
    override public class var layerClass: AnyClass { CAMetalLayer.self }

    private let label: String
    private var scene: MidgarStageScene?
    private var loop: MidgarStageLoop?
    private var lifecycle: [NSObjectProtocol] = []
    private var watchdog: Task<Void, Never>?
    private var isHolding = false
    /// The scale the drawable is drawn at instead of the screen's own, for a stage whose picture is soft enough to
    /// take a smaller one and be enlarged by the screen: a television's deep object, seen from a sofa. Nil draws at
    /// the screen's scale.
    public var drawableScale: CGFloat?

    /// How long the Metal display link has to deliver its first frame before a plain one takes over.
    private static let patienceForAFirstFrame: Duration = .milliseconds(750)

    /// - Parameters:
    ///   - label: how the stage names itself in the log, such as "Opening stage".
    ///   - pixelFormat: the layer's pixel format; the scene's pipelines draw into it.
    ///   - isOpaque: false for a stage whose scene leaves pixels clear, so what lies behind the view shows through
    ///     them. The scene then draws with premultiplied alpha.
    ///   - makeScene: builds the scene from the device and the pixel format. Pipelines are best built here, from
    ///     shaders compiled with the app, since a runtime compile is a visible pause on an older phone.
    public init(
        label: String,
        pixelFormat: MTLPixelFormat = .bgra8Unorm_srgb,
        isOpaque: Bool = true,
        makeScene: (MTLDevice, MTLPixelFormat) throws -> MidgarStageScene
    ) {
        self.label = label
        super.init(frame: .zero)
        self.isOpaque = isOpaque
        backgroundColor = isOpaque ? .black : .clear
        isUserInteractionEnabled = false
        guard let metalLayer, let device = MTLCreateSystemDefaultDevice() else {
            MidgarLog.error("\(label) has no Metal device", category: .ui)
            return
        }
        metalLayer.device = device
        metalLayer.framebufferOnly = true
        metalLayer.isOpaque = isOpaque
        metalLayer.pixelFormat = pixelFormat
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

    private var metalLayer: CAMetalLayer? { layer as? CAMetalLayer }

    /// Whether the stage can draw. Without Metal the caller shows something else.
    public var isRunning: Bool { scene != nil }

    override public func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            stop()
        } else {
            start()
            fitDrawableToScreen()
            keepLayerAtLifeSpeed()
        }
    }

    override public func layoutSubviews() {
        super.layoutSubviews()
        fitDrawableToScreen()
        keepLayerAtLifeSpeed()
    }

    /// Runs the layer's own clock at life speed inside a window whose clock a recording has slowed. The scene slows
    /// itself through the stage's time, and a display link on a slowed layer ticks that many times less often as
    /// well, which leaves holes in the motion. Looked at on every layout, since the window is slowed only once it
    /// is on screen.
    private func keepLayerAtLifeSpeed() {
        var outside: Float = 1
        var above = layer.superlayer
        while let next = above {
            outside *= next.speed
            above = next.superlayer
        }
        let speed = outside > 0 ? 1 / outside : 1
        if layer.speed != speed { layer.speed = speed }
    }

    /// Sizes the drawable in pixels: `drawableScale` when set, the screen's scale otherwise. The scale is the screen's
    /// and not the view's trait, which is still unset when a view is laid out before it joins a window, and a drawable
    /// sized then stays at one pixel a point.
    private func fitDrawableToScreen() {
        guard let metalLayer else { return }
        let screen = window?.screen.scale ?? (traitCollection.displayScale > 0 ? traitCollection.displayScale : 1)
        let scale = drawableScale ?? screen
        metalLayer.contentsScale = scale
        let size = CGSize(width: max(bounds.width * scale, 1), height: max(bounds.height * scale, 1))
        if let loop {
            loop.resize(to: size)
        } else {
            metalLayer.drawableSize = size
        }
    }

    private func start() {
        guard loop == nil, let scene, let metalLayer else { return }
        let fastest = Float(window?.windowScene?.screen.maximumFramesPerSecond ?? 60)
        let loop = MidgarStageLoop(scene: scene, layer: metalLayer, fastestRate: fastest, label: label)
        self.loop = loop
        let center = NotificationCenter.default
        lifecycle = [
            center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak loop] _ in loop?.setPaused(true) },
            center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.resumeAfterBackground() }
            },
        ]
        loop.start()
        if isHolding { loop.setPaused(true) }
        watchdog = Task { [weak self, weak loop] in
            try? await Task.sleep(for: Self.patienceForAFirstFrame)
            guard !Task.isCancelled, let loop, !loop.hasDrawn, self?.isHolding == false else { return }
            loop.fallBackToPlainLink()
        }
    }

    /// Holds the frames, keeping the last one on screen, or lets them run again. For a scene that has nothing left
    /// to move, or a stage that is on screen but out of sight. A stage in a window draws until it is told to hold.
    public func setHolding(_ holding: Bool) {
        isHolding = holding
        loop?.setPaused(holding)
    }

    /// Stops drawing and keeps the last frame on screen, as when a curtain fades the stage away: frames drawn under a
    /// fade compete with it for nothing.
    public func freeze() {
        stop()
    }

    /// Lets the frames run again in the foreground, unless the stage was told to hold them.
    private func resumeAfterBackground() {
        guard !isHolding else { return }
        loop?.setPaused(false)
    }

    private func stop() {
        lifecycle.forEach(NotificationCenter.default.removeObserver)
        lifecycle = []
        watchdog?.cancel()
        watchdog = nil
        loop?.stop()
        loop = nil
    }
}
#endif
