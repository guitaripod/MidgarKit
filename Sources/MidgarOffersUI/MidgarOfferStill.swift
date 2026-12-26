#if canImport(UIKit) && os(iOS)
import MidgarOffers
import MidgarStage
import MidgarUI
import UIKit

/// An offer the way an app draws it, standing still: the ribbon or the sidebar's crown, with nothing to tap and nothing counted. Libra hangs it beside the words while a campaign is written.
@available(iOS 17.0, *)
@MainActor
public final class MidgarOfferStill: UIView {
    /// The places the kit draws itself. The paywall and the store are each app's own.
    public enum Place: Sendable {
        case ribbon
        /// The top of the sidebar, under the name of what the app sells.
        case crown(tier: String)
    }

    /// The widest a ribbon gets, as in the apps.
    private static let widest: CGFloat = 560
    private static let sidebar: CGFloat = 340

    private let ribbon: MidgarOfferRibbonView?
    private let crown: UIView?
    private let height: (CGFloat) -> CGFloat
    private let widest: CGFloat

    public init(_ offer: MidgarOffer, in place: Place, theme: MidgarTheme = .current) {
        switch place {
        case .ribbon:
            let view = MidgarOfferRibbonView(offer: offer, theme: theme) { _ in }
            view.isUserInteractionEnabled = false
            ribbon = view
            crown = nil
            widest = Self.widest
            height = { width in
                view.fit(width: width)
                return view.systemLayoutSizeFitting(CGSize(width: width, height: UIView.layoutFittingCompressedSize.height), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height
            }
        case .crown(let tier):
            let premium = MidgarSidebarPremium(name: tier, symbol: offer.look.symbol, title: "", body: "", action: "", look: MidgarHeroLook(palette: [])).wearing(offer)
            let still = MidgarSidebarPremiumStill(premium)
            ribbon = nil
            crown = still
            widest = Self.sidebar
            height = still.height
        }
        super.init(frame: .zero)
        for view in [ribbon, crown] {
            view.map(addSubview)
        }
        ribbon?.rest()
        crown?.layer.cornerRadius = 22
        crown?.layer.cornerCurve = .continuous
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    public override func sizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: size.width, height: height(min(size.width, widest)).rounded(.up))
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        let width = min(bounds.width, widest)
        let frame = CGRect(x: ((bounds.width - width) / 2).rounded(), y: 0, width: width, height: bounds.height)
        ribbon?.frame = frame
        crown?.frame = frame
    }
}
#endif
