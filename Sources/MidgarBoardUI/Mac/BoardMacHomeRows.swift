#if os(macOS)
import AppKit
import MidgarBoard
import MidgarUI

extension BoardStanding {
    func color(_ theme: MidgarTheme) -> NSColor {
        switch tone {
        case .plain: theme.nsSecondaryLabel
        case .good: theme.nsSuccess
        case .attention: theme.nsWarning
        }
    }
}

/// One of the person's conversations in the list: how it stands, how it began, and what was said last.
final class BoardMacConversationRow: BoardMacView {
    private let symbol = NSImageView()
    private let opening: BoardMacLabel
    private let preview: BoardMacLabel
    private let time: BoardMacLabel
    private let dot: BoardMacGround
    let button: BoardMacRowButton

    init(theme: MidgarTheme, open: @escaping @MainActor () -> Void, delete: @escaping @MainActor () -> Void) {
        opening = .make("", .body, theme.nsLabel, theme: theme, lines: 2)
        preview = .make("", .subheadline, theme.nsSecondaryLabel, theme: theme, lines: 2)
        time = .make("", .caption, theme.nsSecondaryLabel, theme: theme, lines: 1)
        dot = BoardMacGround(theme.nsAccent, radius: 4, theme: theme)
        button = BoardMacRowButton(theme: theme, open: open, delete: delete)
        super.init(theme: theme)
        let parts: [NSView] = [symbol, opening, preview, time, dot]
        parts.forEach { $0.staySilent() }
        (parts + [button]).forEach(addSubview)
    }

    func show(_ line: BoardConversationLine) {
        let look = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        symbol.image = NSImage(systemSymbolName: line.standing.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(look)
        symbol.contentTintColor = line.standing.color(theme)
        opening.stringValue = line.opening
        opening.font = theme.nsFont(.body, weight: line.isUnread ? .semibold : .regular)
        preview.stringValue = line.preview
        time.stringValue = line.time
        dot.isHidden = !line.isUnread
        button.setAccessibilityLabel(BoardVoice.sentences([line.spoken, line.isUnread ? BoardStrings.unread : nil]))
        button.answers(to: line.opening)
    }

    override func fit(_ width: CGFloat) -> CGFloat {
        let edge = theme.spacing.m
        let start = edge + 26
        let hour = time.size(in: 120)
        let room = width - start - edge - hour.width - 10
        let title = opening.size(in: room)
        let last = preview.size(in: room)
        place(symbol, x: edge, y: 11, size: CGSize(width: 18, height: 18), in: width)
        place(opening, x: start, y: 10, size: CGSize(width: room, height: title.height), in: width)
        place(preview, x: start, y: 12 + title.height, size: CGSize(width: room, height: last.height), in: width)
        place(time, x: width - edge - hour.width, y: 11, size: hour, in: width)
        place(dot, x: width - edge - 8, y: 15 + hour.height, size: CGSize(width: 8, height: 8), in: width)
        let height = 22 + title.height + last.height
        button.frame = CGRect(x: 0, y: 0, width: width, height: height)
        return height
    }
}

/// Lies over a row and makes all of it one button, with deleting in its menu.
final class BoardMacRowButton: NSButton {
    private let theme: MidgarTheme
    private let open: @MainActor () -> Void
    private let delete: @MainActor () -> Void
    private var isHovered = false {
        didSet { needsDisplay = true }
    }

    init(theme: MidgarTheme, open: @escaping @MainActor () -> Void, delete: @escaping @MainActor () -> Void) {
        self.theme = theme
        self.open = open
        self.delete = delete
        super.init(frame: .zero)
        title = ""
        isBordered = false
        setButtonType(.momentaryChange)
        target = self
        action = #selector(pressed)
        let menu = NSMenu()
        let item = NSMenuItem(title: BoardStrings.deleteConversation, action: #selector(deletePressed), keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        self.menu = menu
        setAccessibilityCustomActions([NSAccessibilityCustomAction(name: BoardStrings.deleteConversation) { [weak self] in
            self?.delete()
            return true
        }])
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isHighlighted || isHovered else {
            return
        }
        theme.nsLabel.withAlphaComponent(isHighlighted ? 0.1 : 0.04).setFill()
        bounds.fill()
    }

    override var focusRingMaskBounds: NSRect {
        bounds.insetBy(dx: 3, dy: 3)
    }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: focusRingMaskBounds, xRadius: 9, yRadius: 9).fill()
    }

    @objc private func pressed() {
        open()
    }

    @objc private func deletePressed() {
        delete()
    }
}

/// A bug that is known already, with a button to say one has it too, which is all the report it needs.
final class BoardMacKnownRow: BoardMacView {
    private let title: BoardMacLabel
    private let standing: BoardMacLabel
    private var line: BoardKnownLine?
    private let setMeToo: @MainActor (Bool) -> Void
    private lazy var meToo = BoardMacButton(BoardStrings.meToo, symbol: "hand.raised", kind: .choice(theme.nsSecondaryLabel.withAlphaComponent(0.14)), theme: theme, small: true) { [weak self] in
        guard let self, let line else { return }
        setMeToo(!line.isMine)
    }
    private lazy var update = BoardMacButton(BoardStrings.update, kind: .main, theme: theme, small: true) { [weak self] in
        guard let page = self?.line?.page else { return }
        NSWorkspace.shared.open(page)
    }

    init(theme: MidgarTheme, meToo: @escaping @MainActor (Bool) -> Void) {
        title = .make("", .body, theme.nsLabel, theme: theme)
        standing = .make("", .subheadline, theme.nsSecondaryLabel, theme: theme)
        setMeToo = meToo
        super.init(theme: theme)
        [title, standing, self.meToo, update].forEach(addSubview)
    }

    func show(_ line: BoardKnownLine) {
        self.line = line
        title.stringValue = line.title
        standing.stringValue = line.standing.text
        standing.textColor = line.standing.color(theme)
        standing.isHidden = line.standing.text == BoardStrings.statusKnown
        meToo.isHidden = !line.takesMeToo
        meToo.isChosen = line.isMine
        meToo.symbol = line.isMine ? "hand.raised.fill" : "hand.raised"
        meToo.title = line.people > 0 ? "\(BoardStrings.meToo) · \(line.people.formatted())" : BoardStrings.meToo
        meToo.setAccessibilityLabel(line.people > 0 ? "\(BoardStrings.meTooAbout(line.title)), \(line.people.formatted())" : BoardStrings.meTooAbout(line.title))
        meToo.answers(to: BoardStrings.meToo, line.title)
        update.isHidden = line.page == nil
        update.setAccessibilityLabel("\(BoardStrings.update), \(line.title)")
        update.answers(to: BoardStrings.update)
    }

    override func fit(_ width: CGFloat) -> CGFloat {
        let edge = theme.spacing.m
        let button = meToo.isHidden ? (update.isHidden ? nil : update) : meToo
        let size = button?.size(in: width / 2) ?? .zero
        let room = width - edge * 2 - (button == nil ? 0 : size.width + 12)
        let words = title.size(in: room)
        let state = standing.isHidden ? .zero : standing.size(in: room)
        let tall = words.height + (state.height > 0 ? state.height + 2 : 0)
        let height = max(tall, size.height) + 20
        place(title, x: edge, y: (height - tall) / 2, size: CGSize(width: room, height: words.height), in: width)
        place(standing, x: edge, y: (height - tall) / 2 + words.height + 2, size: CGSize(width: room, height: state.height), in: width)
        if let button {
            place(button, x: width - edge - size.width, y: (height - size.height) / 2, size: size, in: width)
        }
        return height
    }
}

/// A heading over a card, with a line under it where one helps.
final class BoardMacHeading: BoardMacView {
    private let words: BoardMacInset

    init(_ title: String, note: String? = nil, theme: MidgarTheme) {
        let pile = BoardMacPile(theme: theme)
        var pieces: [(view: BoardMacView, gap: CGFloat)] = [(BoardMacText(.make(title, .headline, theme.nsLabel, theme: theme), theme: theme, isHeading: true), 0)]
        if let note {
            pieces.append((BoardMacText(.make(note, .footnote, theme.nsSecondaryLabel, theme: theme), theme: theme), 2))
        }
        pile.show(pieces)
        words = BoardMacInset(pile)
        super.init(theme: theme)
        addSubview(words)
    }

    override func fit(_ width: CGFloat) -> CGFloat {
        let height = words.fit(width)
        words.frame = CGRect(x: 0, y: 0, width: width, height: height)
        return height
    }
}
#endif
