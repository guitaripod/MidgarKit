#if os(macOS)
import AppKit
import MidgarUI

/// The way to the app's rating on the Mac: a star and *Rate the App*. A click opens the App Store on its Write a Review sheet, which takes stars alone too. It stands there for everyone and asks nothing first.
@MainActor
public final class MidgarRatingEntryView: MidgarEntryTile {
    private let review: URL
    /// What a click does instead of opening the App Store.
    var opensInstead: (@MainActor () -> Void)?

    /// - Parameters:
    ///   - appStoreID: The app's numeric App Store id.
    ///   - open: What a click does instead of opening the App Store, for an app that asks a grown-up first.
    public init(appStoreID: String, open: (@MainActor () -> Void)? = nil) {
        review = Self.inTheStore(MidgarSettingsRow.writeReviewURL(appStoreID: appStoreID))
        opensInstead = open
        super.init(ground: .painted(BoardRatingPalette.top, BoardRatingPalette.bottom), art: BoardMacStar())
        say(BoardStrings.rateTheApp, BoardStrings.appStore)
        setAccessibilityIdentifier("midgar.rating.entry")
    }

    /// The same address with the App Store's own scheme, without which the Mac opens a browser on its way there.
    static func inTheStore(_ page: URL) -> URL {
        var parts = URLComponents(url: page, resolvingAgainstBaseURL: false)
        parts?.scheme = "macappstore"
        return parts?.url ?? page
    }

    public override func press() {
        guard let opensInstead else {
            NSWorkspace.shared.open(review)
            return
        }
        opensInstead()
    }
}

/// The two ways to say something about an app, side by side at the top of its settings, right under the Midgar portal's card: ``MidgarBugBoardEntryView`` to me, and ``MidgarRatingEntryView`` to everyone on the App Store.
@MainActor
public final class MidgarFeedbackView: NSView {
    private static let gap: CGFloat = 12

    let board: MidgarBugBoardEntryView
    let rating: MidgarRatingEntryView

    /// - Parameters:
    ///   - appStoreID: The app's numeric App Store id.
    ///   - openBoard: What a click on the board's card does instead of opening the board, for an app that asks a grown-up first.
    ///   - openRating: What a click on the rating does instead of opening the App Store, for the same app.
    public init(appStoreID: String, openBoard: (@MainActor () -> Void)? = nil, openRating: (@MainActor () -> Void)? = nil) {
        board = MidgarBugBoardEntryView(open: openBoard)
        rating = MidgarRatingEntryView(appStoreID: appStoreID, open: openRating)
        super.init(frame: NSRect(x: 0, y: 0, width: 360, height: 52))
        [board, rating].forEach(addSubview)
        NotificationCenter.default.addObserver(self, selector: #selector(measure), name: MidgarBugBoard.didChange, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    public override var isFlipped: Bool {
        true
    }

    private func half(of width: CGFloat) -> CGFloat {
        max(0, (width - Self.gap) / 2)
    }

    public override func layout() {
        super.layout()
        let half = half(of: bounds.width)
        let (first, second) = BoardMacDirection.isMirrored ? (rating, board) as (NSView, NSView) : (board, rating)
        first.frame = CGRect(x: 0, y: 0, width: half, height: bounds.height)
        second.frame = CGRect(x: bounds.width - half, y: 0, width: half, height: bounds.height)
    }

    /// The height the cards need at a width, for a host that lays out by itself.
    public func height(in width: CGFloat) -> CGFloat {
        max(board.height(in: half(of: width)), rating.height(in: half(of: width)))
    }

    public override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: height(in: bounds.width))
    }

    public override func setFrameSize(_ newSize: NSSize) {
        let isOther = newSize.width != frame.width
        super.setFrameSize(newSize)
        if isOther {
            measure()
        }
    }

    /// The board's card may have changed its words, and with them the height both take.
    @objc private func measure() {
        invalidateIntrinsicContentSize()
        needsLayout = true
    }
}
#endif
