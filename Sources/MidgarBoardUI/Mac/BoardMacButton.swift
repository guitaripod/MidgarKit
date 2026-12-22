#if os(macOS)
import AppKit
import MidgarUI

/// The board's buttons on the Mac: a pill in the theme's type that answers to the pointer and the keyboard.
final class BoardMacButton: NSButton {
    enum Kind {
        /// The one thing to do here.
        case main
        /// An equal or lesser choice.
        case quiet
        /// One of several to choose from: on the colour given while it is not chosen, on the accent once it is.
        case choice(NSColor)
        /// A few words that do something.
        case plain
        /// The same for something that cannot be undone.
        case destructive
    }

    private let kind: Kind
    private let theme: MidgarTheme
    private let act: @MainActor () -> Void
    private let isSmall: Bool
    private var isHovered = false {
        didSet { needsDisplay = true }
    }
    var symbol: String? {
        didSet { needsDisplay = true }
    }
    var isChosen = false {
        didSet {
            setAccessibilityValue(isChosen)
            needsDisplay = true
        }
    }

    init(_ title: String, symbol: String? = nil, kind: Kind, theme: MidgarTheme, small: Bool = false, action: @escaping @MainActor () -> Void) {
        self.kind = kind
        self.theme = theme
        self.symbol = symbol
        isSmall = small
        act = action
        super.init(frame: .zero)
        self.title = title
        isBordered = false
        setButtonType(.momentaryChange)
        target = self
        self.action = #selector(pressed)
        focusRingType = .exterior
        if case .choice = kind {
            setAccessibilityRole(.checkBox)
            setAccessibilityValue(false)
        }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    @objc private func pressed() {
        act()
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    override func resetCursorRects() {
        if isPlain, isEnabled {
            addCursorRect(bounds, cursor: .pointingHand)
        }
    }

    // MARK: Size

    /// The room the button takes when it may be this wide. A long title wraps.
    func size(in width: CGFloat) -> CGSize {
        let words = textSize(in: width - insets.width * 2 - markWidth)
        let height = max(isSmall ? 24 : isPlain ? 20 : 32, ceil(words.height) + insets.height * 2)
        return CGSize(width: min(width, ceil(words.width) + insets.width * 2 + markWidth), height: height)
    }

    override var intrinsicContentSize: NSSize {
        size(in: .greatestFiniteMagnitude)
    }

    private var isPlain: Bool {
        switch kind {
        case .plain, .destructive: true
        case .main, .quiet, .choice: false
        }
    }

    private var insets: CGSize {
        isPlain ? CGSize(width: 0, height: 2) : isSmall ? CGSize(width: 10, height: 4) : CGSize(width: 14, height: 8)
    }

    private var markWidth: CGFloat {
        mark(.labelColor).map { ceil($0.size.width) + 6 } ?? 0
    }

    private func textSize(in width: CGFloat) -> CGSize {
        words(.labelColor).boundingRect(with: CGSize(width: max(20, width), height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading]).size
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        drawGround()
        let ink = isEnabled ? ink : theme.nsSecondaryLabel
        let mark = mark(ink)
        let markWidth = mark.map { ceil($0.size.width) + 6 } ?? 0
        let text = textSize(in: bounds.width - insets.width * 2 - markWidth)
        let used = ceil(text.width) + markWidth
        let isMirrored = BoardMacDirection.isMirrored
        let left = isPlain ? (isMirrored ? bounds.width - used : 0) : (bounds.width - used) / 2
        if let mark {
            let x = isMirrored ? left + used - mark.size.width : left
            mark.draw(in: CGRect(x: x, y: (bounds.height - mark.size.height) / 2, width: mark.size.width, height: mark.size.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        let start = isMirrored ? left : left + markWidth
        words(ink).draw(with: CGRect(x: start, y: (bounds.height - ceil(text.height)) / 2, width: ceil(text.width), height: ceil(text.height)), options: [.usesLineFragmentOrigin, .usesFontLeading])
    }

    private func drawGround() {
        guard let ground else {
            return
        }
        let path = pill
        ground.setFill()
        path.fill()
        if isEnabled, isHighlighted || isHovered {
            theme.nsLabel.withAlphaComponent(isHighlighted ? 0.14 : 0.06).setFill()
            path.fill()
        }
        if NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast {
            theme.nsSecondaryLabel.setStroke()
            path.stroke()
        }
    }

    private var pill: NSBezierPath {
        let box = bounds.insetBy(dx: 0.5, dy: 0.5)
        let radius = min(box.height / 2, 17)
        return NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius)
    }

    override var focusRingMaskBounds: NSRect {
        bounds
    }

    override func drawFocusRingMask() {
        isPlain ? bounds.insetBy(dx: -3, dy: -1).fill() : pill.fill()
    }

    private var ground: NSColor? {
        switch kind {
        case .main: isEnabled ? theme.nsAccent : theme.nsSecondaryLabel.withAlphaComponent(0.2)
        case .quiet: theme.nsSecondaryLabel.withAlphaComponent(0.14)
        case .choice(let ground): isChosen ? theme.nsAccent : ground
        case .plain, .destructive: nil
        }
    }

    private var ink: NSColor {
        let dims = isPlain && (isHighlighted || isHovered)
        let ink: NSColor = switch kind {
        case .main: theme.accent.ink.nsColor
        case .quiet: theme.nsLabel
        case .choice: isChosen ? theme.accent.ink.nsColor : theme.nsLabel
        case .plain: theme.accentWords.nsColor
        case .destructive: theme.nsDestructive
        }
        return dims ? ink.withAlphaComponent(isHighlighted ? 0.6 : 0.8) : ink
    }

    private func words(_ ink: NSColor) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = isPlain ? .natural : .center
        return NSAttributedString(string: title, attributes: [
            .font: theme.nsFont(isSmall || isPlain ? .footnote : .body, weight: .medium),
            .foregroundColor: ink,
            .paragraphStyle: paragraph
        ])
    }

    private func mark(_ ink: NSColor) -> NSImage? {
        guard let symbol else {
            return nil
        }
        let look = NSImage.SymbolConfiguration(pointSize: isSmall || isPlain ? 11 : 13, weight: .medium).applying(NSImage.SymbolConfiguration(hierarchicalColor: ink))
        return NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(look)
    }
}

/// A button that is only a symbol, on a round ground or on none.
final class BoardMacIconButton: NSButton {
    /// The colour of its ground, or nil for none.
    var ground: NSColor? {
        didSet { needsDisplay = true }
    }
    /// What VoiceOver calls it, where that says more than its tip.
    var name: String {
        didSet { setAccessibilityLabel(name) }
    }
    private let act: @MainActor (NSButton) -> Void
    private let side: CGFloat

    init(symbol: String, label: String, size: CGFloat, weight: NSFont.Weight = .regular, side: CGFloat, action: @escaping @MainActor (NSButton) -> Void) {
        act = action
        self.side = side
        name = label
        super.init(frame: CGRect(x: 0, y: 0, width: side, height: side))
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)?.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size, weight: weight))
        imagePosition = .imageOnly
        isBordered = false
        setButtonType(.momentaryChange)
        toolTip = label
        setAccessibilityLabel(label)
        target = self
        self.action = #selector(pressed)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: side, height: side)
    }

    override var focusRingMaskBounds: NSRect {
        bounds
    }

    override func drawFocusRingMask() {
        NSBezierPath(ovalIn: bounds).fill()
    }

    override func draw(_ dirtyRect: NSRect) {
        if let ground {
            ground.setFill()
            NSBezierPath(ovalIn: bounds).fill()
        }
        super.draw(dirtyRect)
    }

    @objc private func pressed() {
        act(self)
    }
}
#endif
