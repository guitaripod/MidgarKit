#if canImport(UIKit)
import MidgarUI
import UIKit

/// The ladybug as a view, decorative: whatever it stands beside says in words what it means.
final class BoardLadybugView: UIView {
    let bug = BoardLadybug()
    private let side: CGFloat

    init(side: CGFloat) {
        self.side = side
        super.init(frame: CGRect(x: 0, y: 0, width: side, height: side))
        layer.addSublayer(bug.layer)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityIgnoresInvertColors = true
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: side, height: side)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        bug.fit(bounds)
        bug.paint(isDark: traitCollection.userInterfaceStyle == .dark)
    }
}

/// The star as a view, decorative like the ladybug.
final class BoardStarView: UIView {
    private let star = BoardStar()
    private let side: CGFloat

    init(side: CGFloat) {
        self.side = side
        super.init(frame: CGRect(x: 0, y: 0, width: side, height: side))
        layer.addSublayer(star.layer)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityIgnoresInvertColors = true
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: side, height: side)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        star.fit(bounds)
    }
}

/// The leaf with the ladybug. It sways and wiggles its feelers while it is on screen, takes a round when it is tapped, and keeps still under Reduce Motion.
final class BoardMeadowView: UIView {
    private let meadow = BoardMeadow()
    private let height: CGFloat
    private var wiggling: Task<Void, Never>?
    private var hasWalkedIn = false
    /// Whether the ladybug comes walking in the first time the view is on screen.
    var walksIn = true
    /// Whether the leaf sways, which keeps the screen drawing for as long as it is there.
    private let sways: Bool

    init(height: CGFloat, sways: Bool = true) {
        self.height = height
        self.sways = sways
        super.init(frame: .zero)
        layer.addSublayer(meadow.layer)
        isAccessibilityElement = false
        accessibilityIgnoresInvertColors = true
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(wake), name: UIApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(wake), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        meadow.fit(bounds, isMirrored: effectiveUserInterfaceLayoutDirection == .rightToLeft)
        meadow.paint(isDark: traitCollection.userInterfaceStyle == .dark)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        wake()
    }

    /// Brings the picture to life, or stills it. The system drops running animations whenever the app leaves the screen, so this runs again on every return.
    @objc private func wake() {
        wiggling?.cancel()
        let isAlive = window != nil && !UIAccessibility.isReduceMotionEnabled
        meadow.setSwaying(isAlive && sways)
        guard isAlive else {
            return
        }
        if walksIn, !hasWalkedIn {
            meadow.walkIn()
        }
        hasWalkedIn = true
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

    @objc private func tapped() {
        guard !UIAccessibility.isReduceMotionEnabled else {
            return
        }
        MidgarHaptics.shared.play(.impact(.soft))
        meadow.hop()
    }
}
#endif
