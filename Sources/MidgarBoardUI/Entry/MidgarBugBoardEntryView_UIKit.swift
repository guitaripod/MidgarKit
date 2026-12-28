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
    /// The card in its glass form with room around it, which a `UITabBarController` takes as its sidebar's `bottomBarView`: the rows behind it end at a line over the card. A sidebar of an app's own takes ``sidebarFoot(over:)``.
    public static func sidebarFoot() -> UIView {
        BoardFoot(over: nil)
    }

    /// The card in its glass form with room around it, to pin over the end of a sidebar's list. The list goes on behind the glass and comes to rest above it. Leave the list's bottom to the foot, which ends it by the card's lower edge once both are in the sidebar, so that no row peeks out under it.
    public static func sidebarFoot(over list: UIScrollView) -> UIView {
        BoardFoot(over: list)
    }
}

/// The card with room around it, and what it asks of the list behind it: to end where the card does, with room to rest above it however tall its words make it.
private final class BoardFoot: UIView {
    private static let margin: CGFloat = 10

    private weak var list: UIScrollView?
    private let card = MidgarBugBoardEntryView(style: .compact)

    init(over list: UIScrollView?) {
        self.list = list
        super.init(frame: .zero)
        card.embed(in: self, verticalInset: Self.margin, horizontalInset: 12)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        guard let list, let superview, list.isDescendant(of: superview) else {
            return
        }
        list.bottomAnchor.constraint(equalTo: card.bottomAnchor).isActive = true
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        #if os(iOS)
        if #available(iOS 26, *), window != nil, list == nil {
            endSystemListAtCard()
        }
        #endif
    }

    #if os(iOS)
    /// Has the rows of a sidebar that the system lays out itself end at a line over the card. Glass alone shows them bent under the card's own words, which then cannot be read. The system hands its list to nobody, but keeps it right beside what holds the foot.
    @available(iOS 26, *)
    private func endSystemListAtCard() {
        guard let rows = superview?.superview?.subviews.lazy.compactMap({ $0 as? UIScrollView }).first else {
            return
        }
        interactions.filter { $0 is UIScrollEdgeElementContainerInteraction }.forEach(removeInteraction)
        let edge = UIScrollEdgeElementContainerInteraction()
        edge.scrollView = rows
        edge.edge = .bottom
        addInteraction(edge)
        rows.bottomEdgeEffect.style = .hard
    }
    #endif

    override func layoutSubviews() {
        super.layoutSubviews()
        let room = bounds.height - Self.margin
        guard let list, room > 0, list.contentInset.bottom != room else {
            return
        }
        list.contentInset.bottom = room
        list.verticalScrollIndicatorInsets.bottom = room
    }

    /// The room around the card belongs to the rows behind it.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}
#endif
#endif
