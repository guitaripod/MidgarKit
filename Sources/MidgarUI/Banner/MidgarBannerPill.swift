#if canImport(AppKit) && !targetEnvironment(macCatalyst)
import AppKit

/// The banner's button on the Mac: a pill in the accent, its words in the ink that reads well on it. AppKit's own tinted button turns grey once its window is not in front, and an ink chosen for the accent is lost on that.
final class MidgarBannerPill: NSButton {
    private static let inset = CGSize(width: 12, height: 5)
    private let ground: NSColor

    init(_ title: String, theme: MidgarTheme, target: AnyObject, action: Selector) {
        ground = theme.nsAccent
        super.init(frame: .zero)
        self.target = target
        self.action = action
        isBordered = false
        setButtonType(.momentaryChange)
        focusRingType = .exterior
        attributedTitle = NSAttributedString(string: title, attributes: [.foregroundColor: theme.accent.ink.nsColor, .font: theme.nsFont(.subheadline, weight: .medium)])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var intrinsicContentSize: NSSize {
        let words = attributedTitle.size()
        return NSSize(width: ceil(words.width) + Self.inset.width * 2, height: ceil(words.height) + Self.inset.height * 2)
    }

    private var pill: NSBezierPath {
        NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
    }

    override func draw(_ dirtyRect: NSRect) {
        (isHighlighted ? ground.withAlphaComponent(0.8) : ground).setFill()
        pill.fill()
        let words = attributedTitle.size()
        attributedTitle.draw(at: CGPoint(x: (bounds.width - words.width) / 2, y: (bounds.height - words.height) / 2))
    }

    override var focusRingMaskBounds: NSRect {
        bounds
    }

    override func drawFocusRingMask() {
        pill.fill()
    }
}
#endif
