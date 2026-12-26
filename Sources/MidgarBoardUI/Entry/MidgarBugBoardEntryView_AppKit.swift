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
    /// The card in its small form with room around it, to pin under the list of a sidebar, or over its end so that the list goes on behind the glass.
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
