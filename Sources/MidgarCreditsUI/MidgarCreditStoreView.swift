import MidgarCommerce
import MidgarCommerceUI
import MidgarCore
import MidgarCredits
import MidgarStage
import MidgarUI
import SwiftUI

/// The credit store of an app that sells AI credit packs on the Midgar ID wallet: the balance (and the free allowances that renew, when mako reports any), one row per pack with the credits it grants and StoreKit's price, and the result of each purchase.
///
/// The packs come from ``MidgarCredits/offers()`` and a tap runs ``MidgarCredits/buy(_:)``. A credit mako has not confirmed yet shows as a row that stays until ``MidgarCredits/events()`` reports it credited, so the person is never left wondering whether to pay twice. Pass `shortfall` when the person arrives because an action needs more credits than they have. The column is at most 560 points wide and centered, so it reads the same in an iPhone sheet, an iPad or Mac window and the windows of an iPhone Duo, and it follows Dynamic Type up to the accessibility sizes.
///
/// With a `stage` the store opens on the app's moving hero (`MidgarHero`), the same one its paywall shows: it pulses when the person reaches for a pack and celebrates when the credits arrive. The hero takes a fifth of the store's height, so a half-height sheet still shows the balance and the first pack.
///
/// An app whose credit buys a minute of a service passes `unit: .minutes`, so the balance, the packs and every message count minutes. An app whose allowances are bought rather than free (a plan's minutes) names their header with `allowancesTitle`.
///
/// UIKit hosts it in a `UIHostingController(rootView: MidgarCreditStoreView(credits: credits))`.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
public struct MidgarCreditStoreView: View {
    @State private var model: MidgarCreditStoreModel
    @State private var cards: [MidgarHeroCard] = []
    @State private var storeHeight: CGFloat = 0
    private let allowanceTitles: [String: String]
    private let allowancesTitle: String?
    private let unit: MidgarCreditUnit
    private let stage: MidgarPaywallStage?
    private let placement: MidgarSignal.Placement

    @Environment(\.midgarTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameters:
    ///   - credits: The wallet. ``MidgarCredits`` conforms; previews pass a fake.
    ///   - shortfall: How many more credits the person needs, or nil. A banner says so and the smallest pack that covers it is marked.
    ///   - allowanceTitles: The names to show for the free allowances, by the id mako keys them with. An allowance without a name shows its id.
    ///   - allowancesTitle: The header over the allowances, or nil for "Free allowances".
    ///   - unit: What the app calls its credits: credits, or minutes.
    ///   - stage: The app's moving hero for the top of the store, or nil for a store without one.
    ///   - placement: Where the person opened the store from, with which it counts itself as shown. Nil reads as `limit` with a shortfall and as `feature` without one. A store that is a page of a paywall takes the paywall's own, so one visit counts once.
    public init(
        credits: any MidgarCreditStoreSource, shortfall: Int? = nil, allowanceTitles: [String: String] = [:],
        allowancesTitle: String? = nil, unit: MidgarCreditUnit = .credits, stage: MidgarPaywallStage? = nil,
        placement: MidgarSignal.Placement? = nil
    ) {
        self.init(
            model: MidgarCreditStoreModel(source: credits, shortfall: shortfall), allowanceTitles: allowanceTitles,
            allowancesTitle: allowancesTitle, unit: unit, stage: stage, placement: placement)
    }

    init(
        model: MidgarCreditStoreModel, allowanceTitles: [String: String] = [:], allowancesTitle: String? = nil,
        unit: MidgarCreditUnit = .credits, stage: MidgarPaywallStage? = nil, placement: MidgarSignal.Placement? = nil
    ) {
        _model = State(initialValue: model)
        self.allowanceTitles = allowanceTitles
        self.allowancesTitle = allowancesTitle
        self.unit = unit
        self.stage = stage
        self.placement = placement ?? (model.shortfall == nil ? .feature : .limit)
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: theme.spacing.l) {
                if let stage {
                    hero(stage)
                }
                if let shortfall = model.shortfall {
                    MidgarCreditNoticeRow(style: .warning, symbol: "exclamationmark.circle.fill", text: MidgarCreditsUIStrings.creditsShortfall(shortfall, unit: unit))
                }
                MidgarCreditBalanceCard(
                    balance: model.balance,
                    isUnavailable: model.balanceUnavailable,
                    isLoading: model.phase == .loading && model.balance == nil,
                    allowanceTitles: allowanceTitles,
                    allowancesTitle: allowancesTitle,
                    unit: unit
                )
                ForEach(model.confirming) { _ in
                    MidgarCreditConfirmingRow(unit: unit)
                }
                notice
                packs
            }
            .padding(.horizontal, theme.spacing.l)
            .padding(.vertical, theme.spacing.xl)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(theme.background.color.ignoresSafeArea())
        .tint(theme.accent.color)
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { storeHeight = $0 }
        .task { await model.observe() }
        .task { await model.load() }
        .task { cards = await stage?.cards() ?? [] }
        .midgarPaywallShown(from: placement)
    }

    /// The app's hero over the balance. Its light reaches up to the top of the store, out to its edges and down behind the balance.
    private func hero(_ stage: MidgarPaywallStage) -> some View {
        MidgarHero(
            look: stage.look, cards: cards, pulse: model.packsChosen, celebration: model.creditsArrived,
            bleed: EdgeInsets(top: theme.spacing.xl, leading: theme.spacing.l, bottom: 36, trailing: theme.spacing.l),
            label: "Credit store hero"
        )
        .frame(maxWidth: .infinity)
        .frame(height: Self.stageHeight(storeHeight: storeHeight))
    }

    /// A fifth of the store: short in a half-height sheet, where the balance and the first pack must stay in sight, and taller in a full one.
    static func stageHeight(storeHeight: CGFloat) -> CGFloat {
        #if os(tvOS)
        260
        #else
        min(max(storeHeight * 0.2, 96), 168)
        #endif
    }

    @ViewBuilder
    private var notice: some View {
        switch model.notice {
        case .credited(let count):
            MidgarCreditNoticeRow(style: .success, symbol: "checkmark.circle.fill", text: MidgarCreditsUIStrings.creditsAdded(count, unit: unit))
        case .awaitingApproval:
            MidgarCreditNoticeRow(style: .info, symbol: "clock.fill", text: MidgarCreditsUIStrings.creditsAwaitingApproval(unit: unit))
        case .failure(let failure):
            MidgarCreditNoticeRow(style: .failure, symbol: "exclamationmark.triangle.fill", text: failure.message(unit))
        case nil:
            EmptyView()
        }
    }

    @ViewBuilder
    private var packs: some View {
        switch model.phase {
        case .loading:
            ProgressView()
                .accessibilityLabel(MidgarCreditsUIStrings.creditsLoadingPacks(unit: unit))
                .frame(maxWidth: .infinity, minHeight: 120)
        case .unavailable:
            unavailable
        case .ready:
            VStack(spacing: theme.spacing.m) {
                ForEach(model.offers) { offer in
                    MidgarCreditOfferRow(
                        offer: offer,
                        isBuying: model.buyingPackID == offer.pack.id,
                        isEnabled: !model.isBuying,
                        coversShortfall: model.coveringPackID == offer.pack.id,
                        unit: unit,
                        buy: { Task { await model.buy(offer) } }
                    )
                }
            }
        }
    }

    private var unavailable: some View {
        VStack(spacing: theme.spacing.m) {
            Image(systemName: "creditcard.trianglebadge.exclamationmark")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(theme.secondaryLabel.color)
                .accessibilityHidden(true)
            Text(MidgarCreditsUIStrings.creditsPacksUnavailableTitle(unit: unit))
                .midgarFont(.headline)
                .foregroundStyle(theme.label.color)
            Text(MidgarCreditsUIStrings.creditsPacksUnavailableDetail(unit: unit))
                .midgarFont(.subheadline)
                .foregroundStyle(theme.secondaryLabel.color)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(MidgarCreditsUIStrings.tryAgain) {
                Task { await model.retry() }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .modifier(MidgarOnAccentLabel())
        }
        .frame(maxWidth: .infinity, minHeight: 200)
    }
}
