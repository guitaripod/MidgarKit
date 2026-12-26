#if os(macOS)
import AppKit
import MidgarCore
import MidgarUI

/// How the board moves on the Mac: gently, and only by fading for people who asked for less motion.
@MainActor
enum BoardMacMotion {
    static var isReduced: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    /// Lets a view come in from a little below its place.
    static func enter(_ view: NSView, after delay: TimeInterval = 0) {
        guard let layer = view.layer else {
            return
        }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        let rise = CABasicAnimation(keyPath: "transform.translation.y")
        rise.fromValue = isReduced ? 0 : 12
        let entrance = CAAnimationGroup()
        entrance.preferredFrameRateRange = MidgarFrameRate.motion.range()
        entrance.animations = [fade, rise]
        entrance.duration = isReduced ? 0.25 : 0.4
        entrance.beginTime = CACurrentMediaTime() + delay
        entrance.fillMode = .backwards
        entrance.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
        layer.add(entrance, forKey: "entrance")
    }

    /// Lets a view fade in where it is.
    static func appear(_ view: NSView) {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.preferredFrameRateRange = MidgarFrameRate.motion.range()
        (fade.fromValue, fade.duration) = (0, 0.15)
        view.layer?.add(fade, forKey: "appear")
    }
}

/// A view that shows layers drawn with their y growing downwards, as the board's artwork is.
@MainActor
class BoardMacStage: NSView {
    init() {
        super.init(frame: .zero)
        let stage = CALayer()
        stage.isGeometryFlipped = true
        layer = stage
        wantsLayer = true
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var isFlipped: Bool {
        true
    }

    var isDark: Bool {
        effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

/// The ladybug as a view, decorative: whatever it stands beside says in words what it means.
final class BoardMacLadybug: BoardMacStage {
    let bug = BoardLadybug()

    override init() {
        super.init()
        layer?.addSublayer(bug.layer)
    }

    override func layout() {
        super.layout()
        bug.fit(bounds)
        bug.paint(isDark: isDark)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        bug.paint(isDark: isDark)
    }
}

/// The star as a view, decorative like the ladybug.
final class BoardMacStar: BoardMacStage {
    private let star = BoardStar()

    override init() {
        super.init()
        layer?.addSublayer(star.layer)
    }

    override func layout() {
        super.layout()
        star.fit(bounds)
    }
}

/// The leaf with the ladybug. It sways while its window can be seen, takes a round when it is clicked, and keeps still under Reduce Motion.
final class BoardMacMeadow: BoardMacView {
    private let meadow = BoardMeadow()
    private let stage = BoardMacStage()
    private let height: CGFloat
    private var wiggling: Task<Void, Never>?
    private var hasWalkedIn = false

    init(theme: MidgarTheme, height: CGFloat) {
        self.height = height
        super.init(theme: theme)
        stage.layer?.addSublayer(meadow.layer)
        addSubview(stage)
        addGestureRecognizer(NSClickGestureRecognizer(target: self, action: #selector(clicked)))
        setAccessibilityElement(false)
        NotificationCenter.default.addObserver(self, selector: #selector(wake), name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(wake), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    override func fit(_ width: CGFloat) -> CGFloat {
        stage.frame = CGRect(x: 0, y: 0, width: width, height: height)
        meadow.fit(stage.bounds, isMirrored: BoardMacDirection.isMirrored)
        meadow.paint(isDark: stage.isDark)
        return height
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        meadow.paint(isDark: stage.isDark)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        wake()
    }

    /// Brings the picture to life, or stills it while nobody can see it.
    @objc private func wake() {
        wiggling?.cancel()
        let isAlive = window?.occlusionState.contains(.visible) == true && !BoardMacMotion.isReduced
        meadow.setSwaying(isAlive)
        guard isAlive else {
            return
        }
        if !hasWalkedIn {
            hasWalkedIn = true
            meadow.walkIn()
        }
        wiggling = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Double.random(in: 3...7)))
                guard !Task.isCancelled else {
                    return
                }
                self?.meadow.bug.wiggle()
            }
        }
    }

    @objc private func clicked() {
        guard !BoardMacMotion.isReduced else {
            return
        }
        meadow.hop()
    }
}

/// Lets what scrolls under the composer fade into the page's background, so the words in the field are never read through others.
final class BoardMacShore: NSView {
    private let color: NSColor
    private let gradient = CAGradientLayer()

    init(_ color: NSColor) {
        self.color = color
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var isFlipped: Bool {
        true
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsDisplay = true
    }

    override var wantsUpdateLayer: Bool {
        true
    }

    override func updateLayer() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if gradient.superlayer == nil {
            layer?.addSublayer(gradient)
        }
        let isFlipped = gradient.contentsAreFlipped()
        gradient.frame = bounds
        gradient.colors = [0, 0.9, 1].map { color.withAlphaComponent($0).cgColor }
        gradient.locations = [0, NSNumber(value: Double(min(1, 36 / max(1, bounds.height)))), 1]
        gradient.startPoint = CGPoint(x: 0.5, y: isFlipped ? 0 : 1)
        gradient.endPoint = CGPoint(x: 0.5, y: isFlipped ? 1 : 0)
        CATransaction.commit()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}
#endif
