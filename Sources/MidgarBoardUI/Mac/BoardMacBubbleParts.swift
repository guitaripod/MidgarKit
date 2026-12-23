#if os(macOS)
import AppKit
import MidgarBoard
import MidgarUI

/// The message another one answers, in one line behind a small bar: above the words of an answer, and above the field while the person writes one.
final class BoardMacQuote: BoardMacView {
    private let name: BoardMacLabel
    private let words: BoardMacLabel
    private let bar: BoardMacGround
    private let onOpen: (() -> Void)?

    /// - Parameter onOpen: Goes to the message, where there is a way to go.
    init(theme: MidgarTheme, onOpen: (() -> Void)? = nil) {
        self.onOpen = onOpen
        name = .make("", .caption, theme.nsLabel, theme: theme, weight: .semibold, lines: 1)
        words = .make("", .footnote, theme.nsSecondaryLabel, theme: theme, lines: 1)
        bar = BoardMacGround(theme.nsAccent, radius: 1.5, theme: theme)
        super.init(theme: theme)
        [bar, name, words].forEach(addSubview)
        [name, words].forEach { $0.staySilent() }
        words.lineBreakMode = .byTruncatingTail
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    /// - Parameter ink: The colour of the words around it, where they do not stand on the page itself.
    func show(_ quote: MidgarBoardQuote, ink: NSColor? = nil) {
        name.stringValue = BoardVoice.name(quote.author)
        words.stringValue = BoardVoice.text(quote)
        name.textColor = ink ?? theme.accentWords.nsColor
        words.textColor = ink ?? theme.nsSecondaryLabel
        bar.color = ink ?? theme.nsAccent
        setAccessibilityValue(BoardStrings.answers(BoardStrings.said(name.stringValue, words.stringValue)))
    }

    func size(in width: CGFloat) -> CGSize {
        let (top, under) = (name.size(in: width - 10), words.size(in: width - 10))
        return CGSize(width: max(top.width, under.width) + 10, height: top.height + under.height + 2)
    }

    override func layout() {
        super.layout()
        let width = bounds.width
        let top = name.size(in: width - 10)
        place(bar, x: 0, y: 0, size: CGSize(width: 3, height: bounds.height), in: width)
        place(name, x: 9, y: 0, size: CGSize(width: width - 10, height: top.height), in: width)
        place(words, x: 9, y: top.height + 1, size: CGSize(width: width - 10, height: bounds.height - top.height - 1), in: width)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        onOpen == nil || super.hitTest(point) == nil ? nil : self
    }

    override func mouseDown(with event: NSEvent) {
        onOpen?()
    }

    override func resetCursorRects() {
        if onOpen != nil {
            addCursorRect(bounds, cursor: .pointingHand)
        }
    }
}

/// What somebody put on a message: one emoji in a small round frame that overlaps the message's lower edge. A click takes the person's own off.
final class BoardMacBadge: BoardMacView {
    let size = CGSize(width: 30, height: 23)
    private let ground: BoardMacGround
    private let rim: BoardMacGround
    private let emoji: BoardMacLabel
    private let onClick: () -> Void
    private var isMine = false

    init(theme: MidgarTheme, onClick: @escaping () -> Void) {
        self.onClick = onClick
        rim = BoardMacGround(theme.nsBackground, radius: 12, theme: theme)
        ground = BoardMacGround(theme.nsSurface, radius: 10, theme: theme)
        emoji = .make("", .caption, theme.nsLabel, theme: theme, lines: 1)
        super.init(theme: theme)
        emoji.font = .systemFont(ofSize: 12)
        emoji.alignment = .center
        emoji.staySilent()
        [rim, ground, emoji].forEach(addSubview)
    }

    func show(_ reaction: MidgarBoardReaction, isMine: Bool) {
        self.isMine = isMine
        toolTip = isMine ? BoardStrings.removeReaction : nil
        emoji.stringValue = reaction.emoji
    }

    override func layout() {
        super.layout()
        rim.frame = bounds
        ground.frame = bounds.insetBy(dx: 2, dy: 2)
        emoji.frame = CGRect(x: 0, y: (bounds.height - 16) / 2, width: bounds.width, height: 16)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        isMine && super.hitTest(point) != nil ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        onClick()
    }
}

/// The two things to do with a message, beside it while the pointer is on it. The menu of the message has them as well, and VoiceOver as actions.
final class BoardMacTools: BoardMacView {
    private let reply: BoardMacIconButton
    private let react: BoardMacIconButton

    init(theme: MidgarTheme, onReply: @escaping @MainActor () -> Void, onReact: @escaping @MainActor (NSView) -> Void) {
        reply = BoardMacIconButton(symbol: "arrowshape.turn.up.left", label: BoardStrings.reply, size: 12, side: 26) { _ in onReply() }
        react = BoardMacIconButton(symbol: "face.smiling", label: BoardStrings.react, size: 13, side: 26) { onReact($0) }
        super.init(theme: theme)
        for button in [reply, react] {
            button.contentTintColor = theme.nsSecondaryLabel
            button.refusesFirstResponder = true
            button.setAccessibilityElement(false)
            addSubview(button)
        }
    }

    var takesReactions = true {
        didSet { react.isHidden = !takesReactions }
    }

    var size: CGSize {
        CGSize(width: takesReactions ? 54 : 26, height: 26)
    }

    override func layout() {
        super.layout()
        reply.frame = CGRect(x: 0, y: 0, width: 26, height: 26)
        react.frame = CGRect(x: 28, y: 0, width: 26, height: 26)
    }
}

/// Goes to the end of the conversation, and counts what came while the person read further up.
final class BoardMacLatest: BoardMacView {
    static let side: CGFloat = 34
    private let ground: BoardMacGround
    private let button: BoardMacIconButton
    private let badge: BoardMacGround
    private let number: BoardMacLabel
    private var isShown = false

    init(theme: MidgarTheme, onClick: @escaping @MainActor () -> Void) {
        ground = BoardMacGround(theme.nsSurface, radius: Self.side / 2, theme: theme, isRaised: true)
        button = BoardMacIconButton(symbol: "chevron.down", label: BoardStrings.goToLatest, size: 13, weight: .semibold, side: Self.side) { _ in onClick() }
        badge = BoardMacGround(theme.nsAccent, radius: 8, theme: theme)
        number = .make("", .caption, theme.accent.ink.nsColor, theme: theme, weight: .bold, lines: 1)
        super.init(theme: theme)
        button.contentTintColor = theme.nsLabel
        number.alignment = .center
        number.staySilent()
        [ground, button, badge, number].forEach(addSubview)
        isHidden = true
        count = 0
    }

    var count = 0 {
        didSet {
            [badge, number].forEach { $0.isHidden = count == 0 }
            number.stringValue = count.formatted()
            button.setAccessibilityValue(count == 0 ? nil : count.formatted())
            needsLayout = true
        }
    }

    override func layout() {
        super.layout()
        let side = Self.side
        ground.frame = CGRect(x: 0, y: 6, width: side, height: side)
        button.frame = ground.frame
        let width = max(16, number.size(in: side).width + 8)
        badge.frame = CGRect(x: (side - width) / 2, y: 0, width: width, height: 16)
        number.frame = CGRect(x: badge.frame.minX, y: 1, width: width, height: 14)
    }

    func show(_ on: Bool) {
        guard on != isShown else {
            return
        }
        isShown = on
        isHidden = !on
        if on {
            BoardMacMotion.appear(self)
        }
    }
}

/// The line over the first message the person has not read yet.
final class BoardMacUnseen: BoardMacView {
    private let label: BoardMacLabel
    private let lines: [BoardMacGround]

    override init(theme: MidgarTheme) {
        label = .make(BoardStrings.newMessages, .caption, theme.accentWords.nsColor, theme: theme, weight: .semibold, lines: 1)
        lines = (0..<2).map { _ in BoardMacGround(theme.nsAccent.withAlphaComponent(0.35), radius: 0, theme: theme) }
        super.init(theme: theme)
        addSubview(label)
        lines.forEach(addSubview)
    }

    override func fit(_ width: CGFloat) -> CGFloat {
        let size = label.size(in: width)
        let side = (width - size.width) / 2 - 10
        place(label, x: side + 10, y: 0, size: size, in: width)
        place(lines[0], x: 0, y: size.height / 2, size: CGSize(width: side, height: 1), in: width)
        place(lines[1], x: width - side, y: size.height / 2, size: CGSize(width: side, height: 1), in: width)
        return size.height
    }
}
#endif
