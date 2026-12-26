import MidgarOffersUI
import MidgarUI
import SwiftUI

/// How a plan paywall is laid out on an Apple TV. Other platforms ignore it.
public enum MidgarPaywallTelevisionLayout: Sendable, Equatable {
    /// The pitch beside the plans, with a purchase button under them.
    case columns
    /// The app's own picture fills the screen and the offer stands over its foot. Each plan is its own purchase button, so one press opens the App Store's sheet. The paywall draws no background: the app puts the picture behind it.
    case scene
}

extension MidgarPlan {
    /// The one line a plan's button has room for under its price: the introductory offer, what a month of a longer plan works out to, that a monthly plan can be cancelled, or that a one-time product is paid once.
    var sceneLine: String {
        if let trial { return trial.summary }
        return equivalentLine ?? (isSubscription ? MidgarCommerceUIStrings.cancelAnytime : MidgarCommerceUIStrings.payOnceKeepForever)
    }
}

extension MidgarPlanCatalog {
    /// Whether every plan on offer covers the customer's family, so a screen the whole household watches can say it once for all of them.
    var isFamilyShareable: Bool {
        !plans.isEmpty && plans.allSatisfy(\.isFamilyShareable)
    }
}

/// Places its subviews in reading order and starts a new row when the width runs out, so a run of short phrases takes as few rows as each language allows.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
struct MidgarWrappingRows: Layout {
    var spacing: CGFloat
    var rowSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let rows = Self.balancedRows(widths: sizes.map(\.width), spacing: spacing, limit: proposal.width ?? .infinity)
        var widest: CGFloat = 0
        var tall: CGFloat = 0
        for row in rows {
            var width = spacing * CGFloat(row.count - 1)
            var height: CGFloat = 0
            for index in row {
                width += sizes[index].width
                height = max(height, sizes[index].height)
            }
            widest = max(widest, width)
            tall += height
        }
        return CGSize(width: widest, height: tall + rowSpacing * CGFloat(max(rows.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var top = bounds.minY
        for row in Self.balancedRows(widths: sizes.map(\.width), spacing: spacing, limit: bounds.width) {
            let height = row.map { sizes[$0].height }.max() ?? 0
            var leading = bounds.minX
            for index in row {
                subviews[index].place(at: CGPoint(x: leading, y: top + height / 2), anchor: .leading, proposal: ProposedViewSize(sizes[index]))
                leading += sizes[index].width + spacing
            }
            top += height + rowSpacing
        }
    }

    /// The fewest rows that fit, broken where the widest of them is as narrow as it can be, so no phrase is left alone under a full row.
    static func balancedRows(widths: [CGFloat], spacing: CGFloat, limit: CGFloat) -> [[Int]] {
        let fewest = rows(widths: widths, spacing: spacing, limit: limit)
        guard fewest.count > 1 else { return fewest }
        let breaks = widths.indices.flatMap { start in
            widths.indices[start...].map { end in widths[start...end].reduce(0, +) + spacing * CGFloat(end - start) }
        }
        for width in breaks.sorted() where width < limit {
            let candidate = rows(widths: widths, spacing: spacing, limit: width)
            if candidate.count == fewest.count, width >= (widths.max() ?? 0) { return candidate }
        }
        return fewest
    }

    /// Which subviews stand in each row, by index, when each row takes as many as fit.
    static func rows(widths: [CGFloat], spacing: CGFloat, limit: CGFloat) -> [[Int]] {
        var rows: [[Int]] = []
        var used: CGFloat = 0
        for (index, width) in widths.enumerated() {
            if rows.isEmpty || used + spacing + width > limit {
                rows.append([index])
                used = width
            } else {
                rows[rows.count - 1].append(index)
                used += spacing + width
            }
        }
        return rows
    }
}

#if os(tvOS)
/// The offer over the app's picture (``MidgarPaywallTelevisionLayout/scene``): a headline and a line, what Premium holds, then the plans in one row, each a button with its price that buys it. The remote starts on the featured plan. The code to an iPhone is the last tile of the row, and the way out, Restore Purchases and the terms stand under it.
///
/// A purchase clears the offer off the picture and leaves one line of thanks for a moment, after which the app closes the paywall.
@available(tvOS 17.0, *)
struct MidgarTelevisionScene: View {
    let model: MidgarPlanPaywallModel
    let dismiss: MidgarPaywallDismissButton?
    let focus: FocusState<MidgarPaywallFocus?>.Binding
    let buy: (String) -> Void

    @Environment(\.midgarTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Whether the plans take a press yet. A viewer pressing the remote as the offer arrives must not land in the App Store's sheet.
    @State private var isArmed = false

    private static let margin: CGFloat = 90
    private static let tileSpacing: CGFloat = 34
    private static let widestPlan: CGFloat = 480
    private static let armingDelay: Duration = .milliseconds(600)

    private var isUnlocked: Bool { model.successCount > 0 }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            shade
                .opacity(isUnlocked ? 0.55 : 1)
            offer
                .opacity(isUnlocked ? 0 : 1)
            if isUnlocked {
                thanks
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .ignoresSafeArea()
        .animation(.easeInOut(duration: reduceMotion ? 0.01 : 0.7), value: isUnlocked)
        .onChange(of: isUnlocked) { _, unlocked in
            if unlocked { focus.wrappedValue = .purchase }
        }
        .task {
            try? await Task.sleep(for: Self.armingDelay)
            isArmed = true
        }
    }

    /// Darkens the foot of the picture for the words and leaves its upper part alone.
    private var shade: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0.08),
                .init(color: .black.opacity(0.45), location: 0.36),
                .init(color: .black.opacity(0.82), location: 0.62),
                .init(color: .black.opacity(0.95), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var offer: some View {
        VStack(alignment: .leading, spacing: 0) {
            words
            benefits
                .padding(.top, 28)
            choices
                .padding(.top, 38)
            foot
                .padding(.top, 26)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Self.margin)
        .padding(.bottom, 40)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(verbatim: model.configuration.hero.title)
                .midgarFont(.largeTitle)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            if let subtitle = model.configuration.hero.subtitle {
                Text(verbatim: subtitle)
                    .font(.system(size: 31, weight: .medium))
                    .foregroundStyle(.white.opacity(0.86))
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
            }
        }
        .shadow(color: .black.opacity(0.5), radius: 18, y: 4)
        .frame(maxWidth: 1480, alignment: .leading)
    }

    private var benefits: some View {
        MidgarWrappingRows(spacing: 40, rowSpacing: 14) {
            ForEach(model.configuration.hero.features) { feature in
                benefit(feature.title, symbol: feature.symbol)
            }
            if model.catalog.isFamilyShareable {
                benefit(MidgarCommerceUIStrings.familySharingIncluded, symbol: "person.3.fill")
            }
        }
    }

    private func benefit(_ title: String, symbol: String) -> some View {
        Label {
            Text(verbatim: title)
                .foregroundStyle(.white.opacity(0.92))
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(theme.accent.color)
        }
        .font(.system(size: 25, weight: .medium))
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var choices: some View {
        HStack(alignment: .top, spacing: Self.tileSpacing) {
            switch model.phase {
            case .loading:
                ForEach(model.configuration.productIDs, id: \.self) { _ in
                    MidgarTelevisionPlanFace.placeholder
                        .frame(maxWidth: Self.widestPlan)
                }
            case .unavailable:
                unavailable
            case .ready:
                ForEach(model.catalog.plans) { plan in
                    planButton(plan)
                }
            }
            if let handoff = model.configuration.phoneHandoff {
                MidgarTelevisionHandoffTile(handoff: handoff)
            }
        }
        .focusSection()
    }

    private func planButton(_ plan: MidgarPlan) -> some View {
        Button {
            guard isArmed, !model.isBusy, !isUnlocked else { return }
            buy(plan.id)
        } label: {
            Text(verbatim: plan.name)
        }
        .buttonStyle(MidgarTelevisionPlanStyle(plan: plan, isPurchasing: model.isPurchasing && model.selectedID == plan.id))
        .frame(maxWidth: Self.widestPlan)
        .focused(focus, equals: .plan(plan.id))
        .accessibilityLabel(plan.accessibilityLabel)
        .accessibilityHint(MidgarCommerceUIStrings.buysThisPlan)
    }

    private var unavailable: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(MidgarCommerceUIStrings.plansUnavailableDetail)
                .font(.system(size: 27, weight: .medium))
                .foregroundStyle(.white.opacity(0.86))
            Button(MidgarCommerceUIStrings.tryAgain) {
                Task { await model.load() }
            }
        }
        .frame(maxWidth: .infinity, minHeight: MidgarTelevisionPlanFace.height, alignment: .leading)
    }

    /// The way out and Restore Purchases, then the terms of the plan under the remote: how a subscription renews, or what a one-time product weighs against years of the yearly plan.
    private var foot: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 30) {
                if let dismiss {
                    Button(dismiss.title) {
                        guard !isUnlocked else { return }
                        dismiss.action()
                    }
                    .buttonStyle(MidgarFooterLinkStyle())
                    .focused(focus, equals: .dismiss)
                }
                Button {
                    guard !model.isBusy, !isUnlocked else { return }
                    Task { await model.restore() }
                } label: {
                    Text(model.isRestoring ? MidgarCommerceUIStrings.restoring : model.offer == nil ? MidgarCommerceUIStrings.restorePurchases : MidgarPlanOffer.alreadyHaveIt)
                }
                .buttonStyle(MidgarFooterLinkStyle())
                .focused(focus, equals: .restore)
            }
            .font(.system(size: 26, weight: .medium))
            .padding(.leading, -10)
            .focusSection()

            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: MidgarPaywallFooter.addresses(of: model.configuration.links))
                    .lineLimit(1)
                Text(verbatim: terms)
                    .lineLimit(2, reservesSpace: true)
            }
            .font(.system(size: 20))
            .minimumScaleFactor(0.8)
            .foregroundStyle(.white.opacity(0.62))
        }
    }

    private var terms: String {
        guard let plan = model.selectedPlan, !plan.isSubscription else { return MidgarCommerceUIStrings.autoRenewTerms }
        return [plan.offerLine, model.catalog.lifetimeAnchor].compactMap { $0 }.joined(separator: " ")
    }

    /// What is left on the picture once Premium is on. It holds the focus, so the remote still answers to the app while it is up.
    private var thanks: some View {
        Label {
            Text(verbatim: model.configuration.phoneHandoff?.arrived ?? MidgarCommerceUIStrings.purchased)
                .foregroundStyle(.white)
        } icon: {
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(theme.accent.color)
        }
        .font(.system(size: 54, weight: .bold, design: theme.fontDesign.swiftUI))
        .shadow(color: .black.opacity(0.6), radius: 20, y: 4)
        .padding(.horizontal, Self.margin)
        .padding(.bottom, 90)
        .focusable()
        .focused(focus, equals: .purchase)
        .onAppear {
            AccessibilityNotification.Announcement(model.configuration.phoneHandoff?.arrived ?? MidgarCommerceUIStrings.purchased).post()
        }
    }
}

/// A plan as a purchase button: dark over the picture, and the accent with dark words under the remote.
@available(tvOS 17.0, *)
private struct MidgarTelevisionPlanStyle: ButtonStyle {
    let plan: MidgarPlan
    let isPurchasing: Bool

    @Environment(\.isFocused) private var isFocused

    func makeBody(configuration: Configuration) -> some View {
        MidgarTelevisionPlanFace(plan: plan, isFocused: isFocused, isPurchasing: isPurchasing)
            .scaleEffect(configuration.isPressed ? 1.01 : (isFocused ? 1.05 : 1))
            .animation(.easeOut(duration: 0.18), value: isFocused)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// What a plan's button says: its name with the saving, the price with how often, and one line.
@available(tvOS 17.0, *)
struct MidgarTelevisionPlanFace: View {
    let plan: MidgarPlan
    let isFocused: Bool
    let isPurchasing: Bool

    @Environment(\.midgarTheme) private var theme

    static let height: CGFloat = 196
    private static let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Text(verbatim: plan.name)
                    .font(.system(size: 28, weight: .semibold))
                Spacer(minLength: 0)
                if let badge = plan.badge {
                    Text(verbatim: badge)
                        .font(.system(size: 22, weight: .bold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .background(isFocused ? Color.black.opacity(0.16) : theme.accent.color.opacity(0.32), in: Capsule())
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(verbatim: plan.priceLine)
                    .font(.system(size: 42, weight: .bold, design: theme.fontDesign.swiftUI))
                if let regular = plan.regularPrice {
                    Text(verbatim: regular)
                        .strikethrough()
                        .font(.system(size: 28, weight: .medium))
                        .opacity(0.7)
                }
            }
            .minimumScaleFactor(0.6)
            Text(verbatim: plan.sceneLine)
                .font(.system(size: 23, weight: .medium))
                .opacity(0.8)
                .minimumScaleFactor(0.75)
        }
        .lineLimit(1)
        .opacity(isPurchasing ? 0 : 1)
        .modifier(MidgarFocusedLabel(isFocused: isFocused))
        .overlay {
            if isPurchasing {
                ProgressView()
                    .tint(isFocused ? .black : .white)
                    .accessibilityLabel(MidgarCommerceUIStrings.purchasing)
            }
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .leading)
        .background(isFocused ? theme.accent.color : Color.black.opacity(0.5), in: Self.shape)
        .overlay(Self.shape.strokeBorder(.white.opacity(isFocused ? 0 : 0.2), lineWidth: 1.5))
        .shadow(color: theme.accent.color.opacity(isFocused ? 0.45 : 0), radius: 34)
    }

    /// The button's place while the App Store's prices are on the way.
    static var placeholder: some View {
        shape
            .fill(.black.opacity(0.4))
            .overlay(shape.strokeBorder(.white.opacity(0.12), lineWidth: 1.5))
            .overlay { ProgressView().accessibilityLabel(MidgarCommerceUIStrings.loadingPlans) }
            .frame(maxWidth: .infinity)
            .frame(height: height)
    }
}

/// White words over the picture, and the color that reads on the accent under the remote.
@available(tvOS 17.0, *)
private struct MidgarFocusedLabel: ViewModifier {
    let isFocused: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isFocused {
            content.modifier(MidgarOnAccentLabel())
        } else {
            content.foregroundStyle(.white)
        }
    }
}

/// The second way to buy as the last tile of the row: the code to an iPhone and what it is for.
@available(tvOS 17.0, *)
private struct MidgarTelevisionHandoffTile: View {
    let handoff: MidgarPhoneHandoff

    private static let codeSide: CGFloat = 148

    var body: some View {
        HStack(spacing: 22) {
            if let image = MidgarPhoneHandoffPanel.code(for: handoff.url) {
                Image(decorative: image, scale: 1)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: Self.codeSide, height: Self.codeSide)
                    .padding(10)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            Text(verbatim: handoff.title)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(3)
                .minimumScaleFactor(0.8)
        }
        .frame(width: 330, height: MidgarTelevisionPlanFace.height, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(handoff.title)
        .accessibilityHint(handoff.detail)
    }
}
#endif
