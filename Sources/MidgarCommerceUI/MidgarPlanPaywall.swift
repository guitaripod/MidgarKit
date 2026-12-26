import MidgarCommerce
import MidgarCore
import MidgarUI
import StoreKit
import SwiftUI

/// How a plan paywall shares its window between the pitch (picture, headline, benefits) and the purchase (plans, offer, button, legal).
enum MidgarPaywallArrangement: Equatable {
    /// One scrolling column, the purchase bar pinned under it.
    case single
    /// The pitch beside the purchase, each in its own column.
    case twoColumns
    /// A horizontal fold divides the window: the pitch in the region above it, the purchase on the base below.
    case divided

    /// The narrowest window that gets two columns, and only when it is wider than tall: an iPad or a Mac window in landscape, an unfolded iPhone Duo, a TV. A tall window of the same width (an iPad in portrait, a Mac sheet) has room for one comfortable column, not two cramped ones. Decided by the size the paywall is given, not by the device, so a Split View or a resized window follows.
    static let twoColumnMinimumWidth: CGFloat = 700

    /// An accessibility text size keeps one column (a TV has no text size to choose, and its columns are drawn for the 10-foot screen): the plans and their captions would not fit the width of a second one without breaking words.
    static func arrangement(forWidth width: CGFloat, height: CGFloat, fold: MidgarFoldDivision? = nil, isAccessibilitySize: Bool = false) -> MidgarPaywallArrangement {
        if let fold, fold.axis == .rows, fold.isActive {
            return .divided
        }
        return width >= twoColumnMinimumWidth && width > height && !isAccessibilitySize ? .twoColumns : .single
    }
}

/// A paywall that sells subscriptions and a one-time product in one plan picker, on the plain StoreKit API instead of `SubscriptionStoreView`.
///
/// The picker marks the selected plan and states, from StoreKit prices, what the longer plans save against monthly and how many years of the yearly plan the one-time product costs. A free trial the customer may use (``MidgarTrialPolicy``) gets a timeline of today, the reminder and the first charge. The content scrolls above a pinned purchase bar with the guideline 3.1.2 footer, in two columns when the window is wide.
///
/// Every purchase goes through ``MidgarStore/purchase(_:showing:)``: the store gives it the Midgar ID as `appAccountToken`, and verification, the ledger report queue, the signals and the entitlements are the same as for ``MidgarStore/purchase(_:)``. Restore runs ``MidgarStore/restore()``. visionOS needs nothing extra, because the StoreKit purchase action confirms in the view's own scene.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
public struct MidgarPlanPaywall: View {
    private let configuration: MidgarPlanPaywallConfiguration
    private let store: MidgarStore
    private let placement: MidgarSignal.Placement
    private let trialPolicy: MidgarTrialPolicy
    private let dismiss: MidgarPaywallDismissButton?
    private let onEvent: @MainActor (MidgarPaywallEvent) -> Void

    @Environment(\.midgarTheme) private var theme

    /// - Parameters:
    ///   - configuration: The products to sell and the hero the app shows.
    ///   - store: The app's store. Its configured products must include every product of the configuration.
    ///   - placement: Where the person opened it from: `settings`, `entry` for a button they pressed to see what is sold, `feature` or `limit` for a locked feature or a used-up allowance they ran into, `moment` for an offer the app made, `onboarding` or `launch` for the first run. The paywall counts itself as shown with it, so the app does not.
    ///   - trialPolicy: Where offers and renewal prices come from. The default asks StoreKit.
    ///   - dismiss: A button that leaves the paywall, drawn with the footer links. Pass one where the platform has no close control of its own, such as tvOS.
    ///   - onEvent: Called on the main actor for every outcome. Close the paywall on ``MidgarPaywallEvent/isSuccess``.
    public init(
        configuration: MidgarPlanPaywallConfiguration,
        store: MidgarStore,
        placement: MidgarSignal.Placement,
        trialPolicy: MidgarTrialPolicy = MidgarTrialPolicy(),
        dismiss: MidgarPaywallDismissButton? = nil,
        onEvent: @escaping @MainActor (MidgarPaywallEvent) -> Void = { _ in }
    ) {
        self.configuration = configuration
        self.store = store
        self.placement = placement
        self.trialPolicy = trialPolicy
        self.dismiss = dismiss
        self.onEvent = onEvent
    }

    public var body: some View {
        MidgarPlanPaywallContent(configuration: configuration, store: store, trialPolicy: trialPolicy, dismiss: dismiss, onEvent: onEvent)
            .midgarTheme(accented)
            .midgarPaywallShown(from: placement)
    }

    private var accented: MidgarTheme {
        var themed = theme
        if let accent = configuration.accent {
            themed.accent = accent
        }
        return themed
    }
}

@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
struct MidgarPlanPaywallContent: View {
    @State private var model: MidgarPlanPaywallModel
    @State private var fold: MidgarFoldDivision?
    /// The card in front of a hero that tours the benefits.
    @State private var front: String?
    @FocusState private var focus: MidgarPaywallFocus?
    @Environment(\.midgarTheme) private var theme
    @Environment(\.purchase) private var purchaseAction
    @Environment(\.dynamicTypeSize) private var typeSize

    private let dismiss: MidgarPaywallDismissButton?

    init(
        configuration: MidgarPlanPaywallConfiguration,
        store: MidgarStore,
        trialPolicy: MidgarTrialPolicy,
        dismiss: MidgarPaywallDismissButton? = nil,
        onEvent: @escaping @MainActor (MidgarPaywallEvent) -> Void
    ) {
        self.dismiss = dismiss
        _model = State(initialValue: MidgarPlanPaywallModel(configuration: configuration, store: store, trialPolicy: trialPolicy, onEvent: onEvent))
    }

    var body: some View {
        surface
            .modifier(MidgarPaywallBackground(colors: model.configuration.backdrop, isClear: model.configuration.isTelevisionScene))
            .modifier(MidgarOutcomeFeedback(successes: model.successCount, failures: model.failureCount))
            .modifier(MidgarOfferCodeSheet(model: model))
            .tint(theme.accent.color)
            .midgarToast($model.toast)
            .midgarFailureAlert($model.failureMessage)
            .modifier(MidgarPurchaseElsewhereWatch(model: model))
            .task {
                await model.load()
                focusSelectedPlan()
                #if DEBUG
                await rehearseTour()
                #endif
            }
            .task { await model.followOffers() }
            .environment(\.midgarShowsOffer, model.offer != nil)
            .onChange(of: model.selectedID) { _, _ in focusSelectedPlan() }
    }

    /// The offer over the app's picture on a television that asked for it, and the pitch and the plans arranged for the window everywhere else.
    @ViewBuilder
    private var surface: some View {
        #if os(tvOS)
        if model.configuration.isTelevisionScene {
            MidgarTelevisionScene(model: model, dismiss: dismiss, focus: $focus) { id in
                Task { await model.purchase(id, using: { product, options in try await purchaseAction(product, options: options) }) }
            }
            .onChange(of: focus) { _, focused in followFocus(focused) }
        } else {
            arranged
        }
        #else
        arranged
        #endif
    }

    private var arranged: some View {
        GeometryReader { proxy in
            layout(
                MidgarPaywallArrangement.arrangement(forWidth: proxy.size.width, height: proxy.size.height, fold: fold, isAccessibilitySize: typeSize.isAccessibilitySize && !Self.isTV),
                size: proxy.size,
                density: Self.isTV ? .television : .density(forHeight: proxy.size.height, isAccessibilitySize: typeSize.isAccessibilitySize)
            )
            .environment(\.midgarPaywallBackdrop, MidgarPaywallBackdrop(colors: model.configuration.backdrop, size: proxy.size, insets: proxy.safeAreaInsets))
        }
        .midgarFold { fold = $0 }
        .coordinateSpace(name: MidgarPaywallSpace.name)
    }

    #if DEBUG
    /// A run with no hand on the device (`MIDGAR_HERO_REHEARSAL` in the environment): once the hero has rehearsed
    /// by itself, the paywall asks for its last benefit's card the way a tap on that benefit's row does.
    private func rehearseTour() async {
        guard ProcessInfo.processInfo.environment["MIDGAR_HERO_REHEARSAL"] != nil, model.configuration.hero.isTour else { return }
        try? await Task.sleep(for: .seconds(22))
        front = model.configuration.hero.tourStops.last?.card
    }
    #endif

    @ViewBuilder
    private func layout(_ arrangement: MidgarPaywallArrangement, size: CGSize, density: MidgarPaywallBarDensity) -> some View {
        switch arrangement {
        case .single:
            singleColumn(density, height: size.height)
        case .twoColumns:
            twoColumns(height: size.height, fold: fold?.axis == .columns ? fold : nil, density: density)
        case .divided:
            if let fold {
                divided(fold, height: size.height, isAccessibilitySize: typeSize.isAccessibilitySize)
            }
        }
    }

    /// One column. A paywall that tours its benefits keeps the plans and their prices in the first screenful: one
    /// line names the card in front, the plans stand side by side under it, the button states the price, and the
    /// full list of benefits follows the plans, where a tap on a row scrolls back up to its card.
    private func singleColumn(_ density: MidgarPaywallBarDensity, height: CGFloat) -> some View {
        let isTour = model.configuration.hero.isTour && !Self.isTV
        return VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: theme.spacing.xl) {
                        pitch(isCompact: true, windowHeight: height, captionsTour: isTour)
                            .id(MidgarPaywallSpace.top)
                        purchaseChoices(density, tour: isTour ? { feature in
                            front = feature.card
                            withAnimation(.easeInOut(duration: 0.35)) { reader.scrollTo(MidgarPaywallSpace.top, anchor: .top) }
                        } : nil)
                    }
                    .padding(.horizontal, theme.spacing.l)
                    .padding(.vertical, theme.spacing.xl)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                .mask(MidgarScrollFade())
            }
            purchaseBar(density)
        }
    }

    private func twoColumns(height: CGFloat, fold: MidgarFoldDivision?, density: MidgarPaywallBarDensity) -> some View {
        HStack(alignment: .top, spacing: fold == nil ? theme.spacing.xxl : 0) {
            pitchColumn(height: height)
                .frame(width: fold?.frame.minX)
            if let fold {
                Color.clear.frame(width: fold.frame.width)
            }
            purchaseColumn(density, isFoldAligned: fold != nil)
        }
        .padding(.horizontal, fold == nil ? theme.spacing.xl : 0)
    }

    /// On a TV that offers ``MidgarPhoneHandoff`` the code is pinned under the scrolling pitch, so it stays whole on screen in every language however long the pitch runs.
    @ViewBuilder
    private func pitchColumn(height: CGFloat) -> some View {
        if Self.isTV, let handoff = model.configuration.phoneHandoff {
            VStack(spacing: theme.spacing.l) {
                pitchScroll(height: height, fillsHeight: false, gridsFeatures: true)
                MidgarPhoneHandoffPanel(handoff: handoff, hasArrived: model.purchaseArrivedElsewhere)
                    .padding(.horizontal, theme.spacing.l)
                    .frame(maxWidth: Self.pitchColumnWidth)
                    .frame(maxWidth: .infinity)
            }
        } else {
            pitchScroll(height: height, fillsHeight: Self.isTV, gridsFeatures: false)
        }
    }

    private func pitchScroll(height: CGFloat, fillsHeight: Bool, gridsFeatures: Bool) -> some View {
        ScrollView {
            VStack(spacing: theme.spacing.xl) {
                pitch(isCompact: Self.isTV, inlinesSymbol: Self.isTV, windowHeight: height, gridsFeatures: gridsFeatures)
                if Self.isTV {
                    timeline
                }
            }
            .padding(.vertical, Self.isTV ? 0 : theme.spacing.xl)
            .padding(.horizontal, theme.spacing.l)
            .frame(maxWidth: Self.pitchColumnWidth)
            .frame(maxWidth: .infinity, minHeight: fillsHeight ? height : nil, alignment: .top)
        }
        .scrollBounceBehavior(.basedOnSize)
        .mask(MidgarScrollFade())
    }

    @ViewBuilder
    private func purchaseColumn(_ density: MidgarPaywallBarDensity, isFoldAligned: Bool) -> some View {
        let column = VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 0) {
                        purchaseChoices(density)
                        Color.clear.frame(height: 1).id(MidgarPaywallSpace.choicesEnd)
                    }
                    .padding(.horizontal, theme.spacing.l)
                    .padding(.vertical, theme.spacing.xl)
                    .frame(maxWidth: Self.purchaseColumnWidth)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                .mask(MidgarScrollFade())
                .onChange(of: focus) { _, focused in
                    revealChoicesEnd(for: focused, in: reader)
                }
            }
            purchaseBar(density)
        }
        if isFoldAligned {
            column.frame(maxWidth: .infinity)
        } else {
            column.frame(width: Self.purchaseColumnWidth)
        }
    }

    /// A horizontal fold gives the pitch the region above it and the purchase the base below, so the plans and the button stay on the stable half and the fold never cuts a row. The pitch region is short, so it scrolls and fades out at the fold instead of cutting a row in half.
    private func divided(_ fold: MidgarFoldDivision, height: CGFloat, isAccessibilitySize: Bool) -> some View {
        let density = MidgarPaywallBarDensity.density(forHeight: height - fold.frame.maxY, isAccessibilitySize: isAccessibilitySize)
        return VStack(spacing: 0) {
            ScrollView {
                pitch(isCompact: true, windowHeight: fold.frame.minY * 2)
                    .padding(.horizontal, theme.spacing.l)
                    .padding(.vertical, theme.spacing.l)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: fold.frame.minY)
            .mask(MidgarFoldFade())
            Color.clear.frame(height: fold.frame.height)
            purchaseColumn(density, isFoldAligned: true)
        }
    }

    /// The pitch, with a stage hero told which plan is chosen and how many purchases went through.
    private func pitch(isCompact: Bool, inlinesSymbol: Bool = false, windowHeight: CGFloat, captionsTour: Bool = false, gridsFeatures: Bool = false) -> some View {
        MidgarPaywallPitch(
            hero: model.configuration.hero, isCompact: isCompact, inlinesSymbol: inlinesSymbol,
            pulse: model.selectedID, celebration: model.successCount, windowHeight: windowHeight,
            front: model.configuration.hero.isTour ? $front : nil, captionsTour: captionsTour, gridsFeatures: gridsFeatures
        )
    }

    private static var pitchColumnWidth: CGFloat {
        #if os(tvOS)
        860
        #else
        520
        #endif
    }

    private static var purchaseColumnWidth: CGFloat {
        #if os(tvOS)
        840
        #else
        400
        #endif
    }

    /// On a TV the right column is for the plans, the button and the legal text, and the timeline sits in the pitch: a compact hero keeps the pitch inside the screen. The legal text follows the plans rather than the pitch because the remote scrolls only the plans; a pitch over the code that buys on an iPhone has no room left for it and nothing focusable to scroll it.
    private static var isTV: Bool {
        #if os(tvOS)
        true
        #else
        false
        #endif
    }

    /// - Parameter tour: called with the benefit whose row was tapped, where the paywall tours its benefits in one
    ///   column. The plans are then tiles and the benefit rows follow them.
    @ViewBuilder
    private func purchaseChoices(_ density: MidgarPaywallBarDensity, tour: ((MidgarPaywallFeature) -> Void)? = nil) -> some View {
        VStack(spacing: theme.spacing.l) {
            switch model.phase {
            case .loading:
                ProgressView()
                    .accessibilityLabel(MidgarCommerceUIStrings.loadingPlans)
                    .frame(maxWidth: .infinity, minHeight: 160)
            case .unavailable:
                unavailable
            case .ready:
                if tour != nil, !typeSize.isAccessibilitySize, model.catalog.plans.count <= MidgarPlanTiles.mostPlans {
                    MidgarPlanTiles(
                        plans: model.catalog.plans,
                        selectedID: model.selectedID,
                        isEnabled: !model.isBusy,
                        select: { model.select($0) },
                        focus: $focus
                    )
                } else {
                    MidgarPlanPicker(
                        plans: model.catalog.plans,
                        selectedID: model.selectedID,
                        isEnabled: !model.isBusy,
                        select: { model.select($0) },
                        focus: $focus
                    )
                    .onChange(of: focus) { _, focused in
                        followFocus(focused)
                    }
                }
                if let anchor = model.catalog.lifetimeAnchor {
                    MidgarPlanFootnote(text: anchor)
                        .id(MidgarPaywallSpace.lifetimeAnchor)
                }
                if let note = model.configuration.hero.note {
                    MidgarPlanFootnote(text: note)
                }
                if !Self.isTV {
                    timeline
                }
                if let tour {
                    MidgarPaywallFeatureRows(features: model.configuration.hero.features, isCompact: true, front: front, pick: tour)
                        .padding(.top, theme.spacing.s)
                }
                legalTail(density)
            }
        }
    }

    /// The part of the legal footer the purchase bar does not pin, at the end of the scrolling content.
    @ViewBuilder
    private func legalTail(_ density: MidgarPaywallBarDensity) -> some View {
        let terms = !density.pinsTerms && (model.selectedPlan?.isSubscription ?? false)
        if terms || !density.pinsLinks || !density.pinsActions {
            MidgarPaywallFooter(
                planLines: [],
                showsAutoRenew: terms,
                showsActions: !density.pinsActions,
                showsLinks: !density.pinsLinks,
                links: model.configuration.links,
                isRestoring: model.isRestoring,
                restore: { Task { await model.restore() } },
                redeem: redeemAction,
                dismiss: dismiss,
                drawsBackground: false,
                focus: $focus
            )
        }
    }

    @ViewBuilder
    private var timeline: some View {
        if let trial = model.selectedPlan?.trial {
            MidgarTrialTimeline(steps: MidgarTrialTimelineSteps(presentation: trial, includesReminder: model.configuration.showsTrialReminder))
                .transition(.opacity)
        }
    }

    private var unavailable: some View {
        VStack(spacing: theme.spacing.m) {
            Image(systemName: "cart.badge.questionmark")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(theme.secondaryLabel.color)
                .accessibilityHidden(true)
            Text(MidgarCommerceUIStrings.plansUnavailableTitle)
                .midgarFont(.headline)
                .foregroundStyle(theme.label.color)
            Text(MidgarCommerceUIStrings.plansUnavailableDetail)
                .midgarFont(.subheadline)
                .foregroundStyle(theme.secondaryLabel.color)
                .multilineTextAlignment(.center)
            Button(MidgarCommerceUIStrings.tryAgain) {
                Task { await model.load() }
            }
            .midgarPurchaseButtonStyle()
        }
        .frame(maxWidth: .infinity, minHeight: 200)
    }

    /// The pinned bar. A paywall that tours its benefits states the price on the button in every arrangement.
    private func purchaseBar(_ density: MidgarPaywallBarDensity) -> some View {
        MidgarPurchaseBar(
            plan: model.phase == .ready ? model.selectedPlan : nil,
            density: model.phase == .ready ? density : .full,
            links: model.configuration.links,
            isPurchasing: model.isPurchasing,
            isRestoring: model.isRestoring,
            purchase: {
                Task { await model.purchase(using: { product, options in try await purchaseAction(product, options: options) }) }
            },
            restore: { Task { await model.restore() } },
            redeem: redeemAction,
            dismiss: dismiss,
            pricesButton: model.configuration.hero.isTour && !Self.isTV,
            focus: $focus
        )
    }

    private var redeemAction: (() -> Void)? {
        guard model.configuration.offersCodeRedemption, Self.supportsOfferCodes else {
            return nil
        }
        return { model.redeemCode() }
    }

    private static var supportsOfferCodes: Bool {
        #if os(tvOS)
        false
        #elseif os(macOS)
        if #available(macOS 15.0, *) {
            true
        } else {
            false
        }
        #else
        true
        #endif
    }

    /// On a television the remote scrolls the plans only as far as the plan it is on, which leaves what follows the
    /// last plan behind the button: the line that weighs lifetime against years of a subscription, then the terms and
    /// the links. The last plan brings its lifetime line into view, and the button or anything under it brings the
    /// rest, so all of it is read before the purchase.
    private func revealChoicesEnd(for focused: MidgarPaywallFocus?, in reader: ScrollViewProxy) {
        #if os(tvOS)
        let target: String?
        switch focused {
        case .plan(let id): target = id == model.catalog.plans.last?.id && model.catalog.lifetimeAnchor != nil ? MidgarPaywallSpace.lifetimeAnchor : nil
        case .purchase, .restore, .dismiss: target = MidgarPaywallSpace.choicesEnd
        case nil: target = nil
        }
        guard let target else { return }
        withAnimation(.easeInOut(duration: 0.3)) { reader.scrollTo(target, anchor: .bottom) }
        #endif
    }

    /// On tvOS the plan under the remote's focus is the selected one.

    private func followFocus(_ focused: MidgarPaywallFocus?) {
        #if os(tvOS)
        if case .plan(let id) = focused {
            model.select(id)
        }
        #endif
    }

    private func focusSelectedPlan() {
        #if os(tvOS)
        guard focus == nil || focus == .dismiss || focus == .restore else { return }
        if let id = model.selectedID {
            focus = .plan(id)
        } else if dismiss != nil {
            focus = .dismiss
        } else {
            focus = .restore
        }
        #endif
    }
}

/// A line in small type under the plans: the one that compares the one-time product with years of the yearly plan, and the hero's ``MidgarPaywallHero/note``. It wraps onto as many lines as the column needs, and never truncates.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
struct MidgarPlanFootnote: View {
    let text: String

    @Environment(\.midgarTheme) private var theme

    var body: some View {
        Text(verbatim: text)
            .midgarFont(.footnote)
            .foregroundStyle(theme.secondaryLabel.color)
            .multilineTextAlignment(.center)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }
}

/// The last stretch of a scrolling area fades out, which says there is more to scroll without a line cut in half at the edge. The content's own bottom padding is taller than the fade, so the end of the content is never faded. Above the area nothing is masked, so the hero's light rises through a navigation bar to the top of the sheet.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
private struct MidgarScrollFade: View {
    private static let height: CGFloat = 20

    var body: some View {
        VStack(spacing: 0) {
            Color.black
                .ignoresSafeArea(edges: .top)
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: Self.height)
        }
    }
}

/// The last stretch of the pitch region above a fold fades out, which says there is more to scroll without a row cut in half.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
private struct MidgarFoldFade: View {
    private static let height: CGFloat = 40

    var body: some View {
        VStack(spacing: 0) {
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: Self.height)
        }
    }
}

/// A tick of haptic feedback when a purchase or a restore succeeds and a different one when it fails, where the OS has it.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
private struct MidgarOutcomeFeedback: ViewModifier {
    let successes: Int
    let failures: Int

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(visionOS)
        if #available(visionOS 26.0, *) {
            content
                .sensoryFeedback(.success, trigger: successes)
                .sensoryFeedback(.error, trigger: failures)
        } else {
            content
        }
        #else
        content
            .sensoryFeedback(.success, trigger: successes)
            .sensoryFeedback(.error, trigger: failures)
        #endif
    }
}

/// On tvOS, a paywall that offers ``MidgarPhoneHandoff`` waits for the purchase to arrive from the phone for as long as it is up.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
private struct MidgarPurchaseElsewhereWatch: ViewModifier {
    let model: MidgarPlanPaywallModel

    func body(content: Content) -> some View {
        #if os(tvOS)
        content.task { await model.watchForPurchaseElsewhere() }
        #else
        content
        #endif
    }
}

/// The App Store's offer code sheet, where the platform has it.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
private struct MidgarOfferCodeSheet: ViewModifier {
    @Bindable var model: MidgarPlanPaywallModel

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(tvOS)
        content
        #elseif os(macOS)
        if #available(macOS 15.0, *) {
            sheet(content)
        } else {
            content
        }
        #else
        sheet(content)
        #endif
    }

    #if !os(tvOS)
    @available(macOS 15.0, *)
    private func sheet(_ content: Content) -> some View {
        content.offerCodeRedemption(isPresented: $model.isPresentingOfferCodeSheet) { result in
            Task { await model.offerCodeSheetFinished(result) }
        }
    }
    #endif
}
