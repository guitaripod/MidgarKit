#if os(macOS)
import AppKit
import MidgarBoard
import MidgarUI

/// The way to me on the Mac, at the top of an app's settings right under the Midgar portal's card: a clearing with a ladybug on its leaf, a warm line and a button. Once I answered it says so, and a click goes straight to the answer. It keeps itself up to date.
@MainActor
public final class MidgarBugBoardEntryView: NSControl {
    /// How much room the card takes.
    public enum Style: Sendable {
        /// The whole card, for the top of a settings screen.
        case card
        /// A ladybug and two short lines, for the foot of a sidebar.
        case compact
    }

    private let style: Style
    /// What a tap does instead of opening the board.
    var opensInstead: (@MainActor () -> Void)?
    private let backdrop = CAGradientLayer()
    private let title: BoardMacLabel
    private let detail: BoardMacLabel
    private let pillWords: BoardMacLabel
    private let pill: BoardMacGround
    private let badge: BoardMacGround
    private let meadow = BoardMeadow()
    private let stage = BoardMacStage()
    private let bug = BoardMacLadybug()
    private var shown: BoardInvitation?
    private var isPressed = false
    private var hasWalkedIn = false

    /// - Parameters:
    ///   - style: The whole card, or its small form for a sidebar.
    ///   - open: What a tap does instead of opening the board, for an app that asks a grown-up first.
    public init(style: Style = .card, open: (@MainActor () -> Void)? = nil) {
        self.style = style
        opensInstead = open
        let theme = MidgarTheme.board
        title = .make("", .headline, .white, theme: theme, lines: style == .card ? 0 : 1)
        detail = .make("", .subheadline, NSColor(white: 1, alpha: 0.82), theme: theme, lines: style == .card ? 5 : 1)
        pillWords = .make("", .subheadline, BoardCardPalette.action.nsColor, theme: theme, lines: 1)
        pill = BoardMacGround(.white, radius: 15, theme: theme)
        badge = BoardMacGround(BoardPalette.shell.nsColor, radius: 5, theme: theme)
        super.init(frame: NSRect(x: 0, y: 0, width: 360, height: 130))
        wantsLayer = true
        build()
        refresh()
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityIdentifier("midgar.board.entry")
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: MidgarBugBoard.didChange, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    public override var isFlipped: Bool {
        true
    }

    private func build() {
        let corner: CGFloat = style == .card ? 26 : 14
        layer?.cornerRadius = corner
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        layer?.borderColor = NSColor(white: 1, alpha: 0.14).cgColor
        layer?.addSublayer(backdrop)
        title.font = Self.rounded(style == .card ? 18 : 13, .bold)
        detail.font = Self.rounded(style == .card ? 14 : 12, .medium)
        pillWords.font = Self.rounded(13, .bold)
        stage.layer?.addSublayer(meadow.layer)
        let art: [NSView] = style == .card ? [stage] : [bug]
        let parts: [NSView] = style == .card ? [title, detail, pill, pillWords, badge] : [title, detail, badge]
        (art + parts).forEach(addSubview)
        [title, detail, pillWords].forEach { $0.staySilent() }
    }

    private static func rounded(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        let plain = NSFont.systemFont(ofSize: size, weight: weight)
        return plain.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? plain
    }

    // MARK: Keeping up

    @objc private func refresh() {
        show(.now)
    }

    func show(_ now: BoardInvitation) {
        guard now != shown else {
            return
        }
        shown = now
        title.stringValue = style == .card || now.isAnswer ? now.title : MidgarBugBoard.title
        detail.stringValue = style == .card || now.isAnswer ? now.detail : BoardStrings.writeToMe
        pillWords.stringValue = now.action
        badge.isHidden = !now.isAnswer
        setAccessibilityLabel(now.spoken)
        invalidateIntrinsicContentSize()
        needsLayout = true
    }

    // MARK: Layout

    /// The card's height at a width, and where its parts are then.
    private func arrange(in width: CGFloat, isPlacing: Bool) -> CGFloat {
        style == .card ? arrangeCard(in: width, isPlacing: isPlacing) : arrangeCompact(in: width, isPlacing: isPlacing)
    }

    private func arrangeCard(in width: CGFloat, isPlacing: Bool) -> CGFloat {
        let hasArt = width >= 270
        let room = max(80, width - 20 - (hasArt ? 126 : 20))
        let sizes = [title, detail, pillWords].map { $0.size(in: room) }
        let pillSize = CGSize(width: sizes[2].width + 30, height: sizes[2].height + 13)
        let height = 18 + sizes[0].height + 4 + sizes[1].height + 12 + pillSize.height + 18
        guard isPlacing else {
            return height
        }
        var y: CGFloat = 18
        put(title, x: 20, y: y, size: CGSize(width: room, height: sizes[0].height))
        y += sizes[0].height + 4
        put(detail, x: 20, y: y, size: CGSize(width: room, height: sizes[1].height))
        y += sizes[1].height + 12
        put(pill, x: 22, y: y, size: pillSize)
        put(pillWords, x: 37, y: y + 6.5, size: sizes[2])
        put(badge, x: 22 + pillSize.width - 9, y: y - 3, size: CGSize(width: 11, height: 11))
        stage.isHidden = !hasArt
        put(stage, x: width - 142, y: height - 98, size: CGSize(width: 168, height: 84))
        meadow.fit(stage.bounds, isMirrored: BoardMacDirection.isMirrored)
        meadow.paint(isDark: stage.isDark)
        return height
    }

    private func arrangeCompact(in width: CGFloat, isPlacing: Bool) -> CGFloat {
        let room = max(40, width - 54)
        let (top, under) = (title.size(in: room), detail.size(in: room))
        let height = max(48, top.height + under.height + 17)
        guard isPlacing else {
            return height
        }
        let start = (height - top.height - under.height - 1) / 2
        put(bug, x: 10, y: (height - 30) / 2, size: CGSize(width: 30, height: 30))
        put(title, x: 48, y: start, size: CGSize(width: room, height: top.height))
        put(detail, x: 48, y: start + top.height + 1, size: CGSize(width: room, height: under.height))
        put(badge, x: 33, y: (height - 30) / 2, size: CGSize(width: 10, height: 10))
        return height
    }

    private func put(_ part: NSView, x: CGFloat, y: CGFloat, size: CGSize) {
        let left = BoardMacDirection.isMirrored ? bounds.width - x - size.width : x
        part.frame = CGRect(x: left, y: y, width: size.width, height: size.height).integral
    }

    public override func layout() {
        super.layout()
        backdrop.frame = bounds
        backdrop.startPoint = CGPoint(x: 0.2, y: 0)
        backdrop.endPoint = CGPoint(x: 0.8, y: 1)
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        backdrop.colors = [BoardCardPalette.top, BoardCardPalette.bottom].map { color in
            let value = color.resolved(isDark: isDark)
            return CGColor(srgbRed: value.red, green: value.green, blue: value.blue, alpha: value.alpha)
        }
        let height = arrange(in: bounds.width, isPlacing: true)
        if abs(height - bounds.height) > 1 {
            invalidateIntrinsicContentSize()
        }
    }

    /// The height the card needs at a width, for a host that lays out by itself.
    public func height(in width: CGFloat) -> CGFloat {
        ceil(arrange(in: width, isPlacing: false))
    }

    public override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: height(in: bounds.width))
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, style == .card, !hasWalkedIn, !BoardMacMotion.isReduced {
            hasWalkedIn = true
            meadow.walkIn()
        }
    }

    // MARK: Under the pointer and the keyboard

    public override var acceptsFirstResponder: Bool {
        true
    }

    public override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: layer?.cornerRadius ?? 0, yRadius: layer?.cornerRadius ?? 0).fill()
    }

    public override var focusRingMaskBounds: NSRect {
        bounds
    }

    /// The whole card is one button; none of its parts takes a click for itself.
    public override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    public override func mouseDown(with event: NSEvent) {
        isPressed = true
        alphaValue = 0.9
    }

    public override func mouseUp(with event: NSEvent) {
        alphaValue = 1
        defer { isPressed = false }
        guard isPressed, bounds.contains(convert(event.locationInWindow, from: nil)) else {
            return
        }
        open()
    }

    public override func keyDown(with event: NSEvent) {
        guard event.charactersIgnoringModifiers == " " || event.keyCode == 36 else {
            super.keyDown(with: event)
            return
        }
        open()
    }

    private func open() {
        guard let opensInstead else {
            MidgarBugBoard.open()
            return
        }
        opensInstead()
    }

    public override func accessibilityPerformPress() -> Bool {
        open()
        return true
    }
}

extension MidgarBugBoard {
    /// The card in its small form with room around it, to pin under the list of a sidebar.
    public static func sidebarFoot() -> NSView {
        let foot = NSView()
        let card = MidgarBugBoardEntryView(style: .compact)
        card.translatesAutoresizingMaskIntoConstraints = false
        foot.addSubview(card)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: foot.topAnchor, constant: 10),
            card.bottomAnchor.constraint(equalTo: foot.bottomAnchor, constant: -10),
            card.leadingAnchor.constraint(equalTo: foot.leadingAnchor, constant: 10),
            card.trailingAnchor.constraint(equalTo: foot.trailingAnchor, constant: -10)
        ])
        return foot
    }
}
#endif
