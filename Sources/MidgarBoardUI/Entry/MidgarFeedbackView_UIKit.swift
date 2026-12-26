#if canImport(UIKit) && !os(watchOS) && !os(tvOS)
import MidgarUI
import UIKit

/// The way to the app's rating: a star and *Rate the App*. A tap opens the App Store on its Write a Review sheet, which takes stars alone too. It stands there for everyone and asks nothing first.
@MainActor
public final class MidgarRatingEntryView: MidgarEntryTile {
    private let review: URL
    /// What a tap does instead of opening the App Store.
    var opensInstead: (@MainActor () -> Void)?

    /// - Parameters:
    ///   - appStoreID: The app's numeric App Store id.
    ///   - open: What a tap does instead of opening the App Store, for an app that asks a grown-up first.
    public init(appStoreID: String, open: (@MainActor () -> Void)? = nil) {
        review = MidgarSettingsRow.writeReviewURL(appStoreID: appStoreID)
        opensInstead = open
        super.init(ground: .painted(BoardRatingPalette.top, BoardRatingPalette.bottom), art: BoardStarView(side: 34 * Self.scale))
        say(BoardStrings.rateTheApp, BoardStrings.appStore)
        accessibilityIdentifier = "midgar.rating.entry"
    }

    override func open() {
        guard let opensInstead else {
            UIApplication.shared.open(review)
            return
        }
        opensInstead()
    }
}

/// The two ways to say something about an app, side by side at the top of its settings, right under the Midgar portal's card: ``MidgarBugBoardEntryView`` to me, and ``MidgarRatingEntryView`` to everyone on the App Store. At the accessibility text sizes one stands under the other.
///
/// ```swift
/// MidgarSettingsViewController(sections: sections, portalCards: [MidgarEntryView(config: config), MidgarFeedbackView(appStoreID: "6705124497")])
/// ```
@MainActor
public final class MidgarFeedbackView: UIView {
    let board: MidgarBugBoardEntryView
    let rating: MidgarRatingEntryView
    private let row: UIStackView

    /// - Parameters:
    ///   - appStoreID: The app's numeric App Store id.
    ///   - openBoard: What a tap on the board's card does instead of opening the board, for an app that asks a grown-up first.
    ///   - openRating: What a tap on the rating does instead of opening the App Store, for the same app.
    public init(appStoreID: String, openBoard: (@MainActor () -> Void)? = nil, openRating: (@MainActor () -> Void)? = nil) {
        board = MidgarBugBoardEntryView(open: openBoard)
        rating = MidgarRatingEntryView(appStoreID: appStoreID, open: openRating)
        row = UIStackView(arrangedSubviews: [board, rating])
        super.init(frame: CGRect(x: 0, y: 0, width: 360, height: 64))
        row.spacing = 12
        fill(with: row)
        arrange()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Pins the cards inside `container`, as the Midgar portal's card does it, so that a host places both the same way.
    public func embed(in container: UIView, verticalInset: CGFloat = 8, horizontalInset: CGFloat = 0) {
        container.fill(with: self, insets: NSDirectionalEdgeInsets(top: verticalInset, leading: horizontalInset, bottom: verticalInset, trailing: horizontalInset))
    }

    private func arrange() {
        row.axis = traitCollection.isAccessibilitySize ? .vertical : .horizontal
        row.distribution = traitCollection.isAccessibilitySize ? .fill : .fillEqually
    }

    public override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        arrange()
    }

    public override func sizeThatFits(_ size: CGSize) -> CGSize {
        systemLayoutSizeFitting(CGSize(width: size.width, height: UIView.layoutFittingCompressedSize.height), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
    }
}
#endif
