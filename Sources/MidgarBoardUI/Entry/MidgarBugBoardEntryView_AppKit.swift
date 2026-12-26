#if os(macOS)
import AppKit
import MidgarBoard
import MidgarUI

/// The way to me on the Mac: a ladybug, what the board is called and *Write to Me*. Once I answered it says so, and a click goes straight to the answer. It keeps itself up to date.
///
/// At the top of an app's settings it shares a row with the app's rating, in a ``MidgarFeedbackView``; a page that wants it alone puts it in by itself.
@MainActor
public final class MidgarBugBoardEntryView: MidgarEntryTile {
    /// What the card stands on.
    public enum Style: Sendable {
        /// A green clearing, for a page.
        case card
        /// Liquid Glass, for the foot of a sidebar.
        case compact
    }

    private let style: Style
    /// What a tap does instead of opening the board.
    var opensInstead: (@MainActor () -> Void)?
    private var shown: BoardInvitation?

    /// - Parameters:
    ///   - style: What the card stands on: green on a page, glass in a sidebar.
    ///   - open: What a tap does instead of opening the board, for an app that asks a grown-up first.
    public init(style: Style = .card, open: (@MainActor () -> Void)? = nil) {
        self.style = style
        opensInstead = open
        super.init(ground: style == .card ? .painted(BoardCardPalette.top, BoardCardPalette.bottom) : .glass, art: BoardMacLadybug())
        refresh()
        setAccessibilityIdentifier("midgar.board.entry")
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: MidgarBugBoard.didChange, object: nil)
    }

    @objc private func refresh() {
        show(.now)
    }

    func show(_ now: BoardInvitation) {
        guard now != shown else {
            return
        }
        shown = now
        say(now.title, style == .card ? now.brief : now.detail, hasNews: now.isAnswer)
        setAccessibilityHelp(now.offer)
    }

    public override func press() {
        guard let opensInstead else {
            MidgarBugBoard.open()
            return
        }
        opensInstead()
    }
}

extension MidgarBugBoard {
    /// The card in its glass form with room around it, to pin over the end of a sidebar's list. The list goes on behind the glass and comes to rest above it. Leave the list's bottom to the foot, which ends it by the card's lower edge once both are in the sidebar.
    public static func sidebarFoot(over list: NSScrollView) -> NSView {
        BoardMacFoot(over: list)
    }
}

/// The card with room around it, and what it asks of the list behind it. The list's room is an additional safe area, so that a list which makes way for the window's bar by itself goes on doing so.
private final class BoardMacFoot: NSView {
    private static let margin: CGFloat = 10

    private weak var list: NSScrollView?
    private let card = MidgarBugBoardEntryView(style: .compact)

    init(over list: NSScrollView) {
        self.list = list
        super.init(frame: .zero)
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: topAnchor, constant: Self.margin),
            card.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.margin),
            card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.margin),
            card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.margin)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        guard let list, let superview, list.isDescendant(of: superview) else {
            return
        }
        list.bottomAnchor.constraint(equalTo: card.bottomAnchor).isActive = true
    }

    override func layout() {
        super.layout()
        let room = bounds.height - Self.margin
        guard let list, room > 0, list.additionalSafeAreaInsets.bottom != room else {
            return
        }
        list.additionalSafeAreaInsets.bottom = room
    }

    /// The room around the card belongs to the rows behind it.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }
}
#endif
