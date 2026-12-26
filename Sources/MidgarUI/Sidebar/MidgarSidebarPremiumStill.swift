#if canImport(UIKit) && os(iOS)
import UIKit

/// The sidebar's crown and the tier's card on their own, at the width a sidebar has, for looking at what a tier will wear without opening a sidebar.
@available(iOS 17.0, *)
@MainActor
package final class MidgarSidebarPremiumStill: UIView {
    private let crown = MidgarSidebarCrown()
    private let card = MidgarSidebarPremiumCell(frame: .zero)
    private let premium: MidgarSidebarPremium

    package init(_ premium: MidgarSidebarPremium) {
        self.premium = premium
        super.init(frame: .zero)
        overrideUserInterfaceStyle = .dark
        backgroundColor = UIColor(white: 0.06, alpha: 1)
        clipsToBounds = true
        isUserInteractionEnabled = false
        crown.cards = { _ in [] }
        addSubview(crown)
        addSubview(card)
        card.show(premium, front: nil, lockedLabel: nil)
        crown.show(premium)
        crown.panelShows = true
        isAccessibilityElement = true
        accessibilityLabel = premium.spokenValue
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The height the card takes at a width.
    package func height(in width: CGFloat) -> CGFloat {
        card.contentView.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel
        ).height
    }

    package override func layoutSubviews() {
        super.layoutSubviews()
        crown.frame = bounds
        card.frame = bounds
        crown.place(MidgarSidebarCrown.Placement(card: bounds, scrolled: 0, bar: 0, statusBar: 0))
    }
}
#endif
