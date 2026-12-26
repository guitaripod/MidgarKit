#if canImport(UIKit) && !os(watchOS)
import MidgarBoard
import MidgarUI
import UIKit

/// The way to me: a ladybug, what the board is called and *Write to Me*. Once I answered it says so, and a tap goes straight to the answer. It keeps itself up to date.
///
/// At the top of an app's settings it shares a row with the app's rating, in a ``MidgarFeedbackView``; a page that wants it alone puts it in by itself.
@MainActor
public final class MidgarBugBoardEntryView: MidgarEntryTile {
    /// What the card stands on.
    public enum Style: Sendable {
        /// A green clearing, for a page.
        case card
        /// Liquid Glass, for the foot of a sidebar, whose list goes on behind it.
        case compact
    }

    private let style: Style
    /// What a tap does instead of opening the board.
    var opensInstead: (@MainActor () -> Void)?
    private var shown: BoardInvitation?

    /// - Parameters:
    ///   - style: What the card stands on: green on a page, glass over a sidebar's list.
    ///   - open: What a tap does instead of opening the board, for an app that asks a grown-up first.
    public init(style: Style = .card, open: (@MainActor () -> Void)? = nil) {
        self.style = style
        opensInstead = open
        super.init(ground: style == .card ? .painted(BoardCardPalette.top, BoardCardPalette.bottom) : .glass, art: BoardLadybugView(side: 34 * Self.scale))
        refresh()
        accessibilityIdentifier = "midgar.board.entry"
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
        accessibilityHint = now.offer
    }

    override func open() {
        guard let opensInstead else {
            MidgarBugBoard.open(from: nearestViewController)
            return
        }
        opensInstead()
    }

    private var nearestViewController: UIViewController? {
        sequence(first: self as UIResponder, next: \.next).lazy.compactMap { $0 as? UIViewController }.first
    }
}

#if !os(tvOS)
extension MidgarBugBoard {
    /// The card in its small form with room around it, for the foot of a sidebar. A `UITabBarController` takes it as its sidebar's `bottomBarView`; any other sidebar pins it over its list and lets the list end above it.
    public static func sidebarFoot() -> UIView {
        let foot = UIView()
        MidgarBugBoardEntryView(style: .compact).embed(in: foot, verticalInset: 10, horizontalInset: 12)
        return foot
    }
}
#endif
#endif
