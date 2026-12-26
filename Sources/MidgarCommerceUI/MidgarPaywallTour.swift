import MidgarStage
import MidgarUI
import SwiftUI

/// One line under the headline that names the card in front of a paywall's hero: the benefit that card shows, with
/// a dot for every benefit that has a card. It follows the hero as its hand moves along, and a tap moves the hand
/// to the next card. Every benefit's line is laid out at once and only the one in front is shown, so the plans
/// below never move when the line changes.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
struct MidgarPaywallTourCaption: View {
    /// The benefits that have a card, in the order their cards hang.
    let features: [MidgarPaywallFeature]
    @Binding var front: String?

    @Environment(\.midgarTheme) private var theme

    var body: some View {
        Button(action: { step(1) }) {
            VStack(spacing: theme.spacing.s) {
                ZStack {
                    ForEach(features) { feature in
                        line(feature)
                            .opacity(feature.id == shown?.id ? 1 : 0)
                            .animation(Self.change(showing: feature.id == shown?.id), value: shown?.id)
                    }
                }
                dots
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .animation(.easeInOut(duration: 0.25), value: shown?.id)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [shown?.title, shown?.detail].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityValue(Text(verbatim: "\(place + 1)/\(features.count)"))
        .accessibilityAdjustableAction { direction in
            step(direction == .increment ? 1 : -1)
        }
    }

    /// The benefit whose card is in front. Before the hero has said, and where it cannot, the first one.
    private var shown: MidgarPaywallFeature? {
        features.first { $0.card == front } ?? features.first
    }

    private var place: Int {
        features.firstIndex { $0.id == shown?.id } ?? 0
    }

    private func step(_ by: Int) {
        guard !features.isEmpty else { return }
        front = features[(place + by + features.count) % features.count].card
    }

    private func line(_ feature: MidgarPaywallFeature) -> some View {
        VStack(spacing: theme.spacing.xxs) {
            (Text(Image(systemName: feature.symbol)).foregroundStyle(theme.accent.color) + Text(verbatim: "  " + feature.title))
                .midgarFont(.body)
                .fontWeight(.medium)
                .foregroundStyle(theme.label.color)
            if let detail = feature.detail {
                Text(verbatim: detail)
                    .midgarFont(.subheadline)
                    .foregroundStyle(theme.secondaryLabel.color)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var dots: some View {
        HStack(spacing: Self.dotSize) {
            ForEach(features) { feature in
                Capsule()
                    .fill(feature.id == shown?.id ? theme.accent.color : theme.secondaryLabel.color.opacity(0.35))
                    .frame(width: feature.id == shown?.id ? Self.dotSize * 3 : Self.dotSize, height: Self.dotSize)
            }
        }
        .accessibilityHidden(true)
    }

    /// How a line's words change: the old ones are gone before the new ones arrive, so two lines are never read
    /// through each other.
    private static func change(showing: Bool) -> Animation {
        showing ? .easeIn(duration: 0.18).delay(0.12) : .easeOut(duration: 0.12)
    }

    private static let dotSize: CGFloat = 6
}

/// The benefit rows of a paywall. Where the hero hangs a card for a benefit, its row can be told to answer a tap,
/// and the row of the card in front is marked.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
struct MidgarPaywallFeatureRows: View {
    let features: [MidgarPaywallFeature]
    let isCompact: Bool
    /// The card in front of the hero, whose row is marked. Nil marks none.
    var front: String?
    /// Called with a benefit that has a card when its row is tapped. Nil leaves the rows as text.
    var pick: ((MidgarPaywallFeature) -> Void)?

    @Environment(\.midgarTheme) private var theme
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = MidgarPaywallFeatureRows.baseIconWidth

    var body: some View {
        VStack(alignment: .leading, spacing: isCompact ? theme.spacing.s : theme.spacing.m) {
            ForEach(features) { feature in
                if let pick, feature.card != nil {
                    Button(action: { pick(feature) }) { row(feature) }
                        .buttonStyle(.plain)
                } else {
                    row(feature)
                }
            }
        }
        .frame(maxWidth: Self.width, alignment: .leading)
        .frame(maxWidth: .infinity)
    }

    private func row(_ feature: MidgarPaywallFeature) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: theme.spacing.m) {
            Image(systemName: feature.symbol)
                .foregroundStyle(theme.accent.color)
                .frame(width: iconWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: theme.spacing.xxs) {
                Text(verbatim: feature.title)
                    .midgarFont(.body)
                    .foregroundStyle(theme.label.color)
                if let detail = feature.detail {
                    Text(verbatim: detail)
                        .midgarFont(.subheadline)
                        .foregroundStyle(theme.secondaryLabel.color)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .background {
            if let front, feature.card == front {
                RoundedRectangle(cornerRadius: theme.radius.medium, style: .continuous)
                    .fill(theme.accent.color.opacity(0.12))
                    .padding(.horizontal, -theme.spacing.s)
                    .padding(.vertical, -theme.spacing.xs)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private static var baseIconWidth: CGFloat {
        #if os(tvOS)
        56
        #else
        34
        #endif
    }

    private static var width: CGFloat {
        #if os(tvOS)
        820
        #else
        480
        #endif
    }
}

/// Up to three plans side by side, each a tile with its name and its price, so every plan and what it costs fits
/// in the first screenful of a phone. The badge of a plan sits on its tile's top edge, and the lines a plan's card
/// would state follow under the row for the plan that is chosen.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
struct MidgarPlanTiles: View {
    let plans: [MidgarPlan]
    let selectedID: String?
    let isEnabled: Bool
    let select: (String) -> Void
    let focus: FocusState<MidgarPaywallFocus?>.Binding

    @Environment(\.midgarTheme) private var theme

    /// The most plans a row of tiles holds. More, or an accessibility text size, takes the list of cards.
    static let mostPlans = 3

    var body: some View {
        VStack(spacing: theme.spacing.m) {
            HStack(alignment: .top, spacing: theme.spacing.s) {
                ForEach(plans) { plan in
                    tile(plan)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, Self.badgeRise)
            if let chosen = plans.first(where: { $0.id == selectedID }) {
                VStack(spacing: theme.spacing.xxs) {
                    ForEach(chosen.detailLines, id: \.self) { line in
                        Text(verbatim: line)
                            .midgarFont(.subheadline)
                            .foregroundStyle(theme.secondaryLabel.color)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            }
        }
        .disabled(!isEnabled)
        .modifier(MidgarSelectionFeedback(trigger: selectedID))
        .accessibilityElement(children: .contain)
    }

    /// A plan's tile. While one plan shows a struck-through price, the others keep its line free, so the names and prices stand level.
    private func tile(_ plan: MidgarPlan) -> some View {
        let isSelected = plan.id == selectedID
        return Button(action: { select(plan.id) }) {
            VStack(spacing: theme.spacing.xs) {
                Text(verbatim: plan.name)
                    .midgarFont(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(isSelected ? theme.label.color : theme.secondaryLabel.color)
                Text(verbatim: plan.priceLine)
                    .midgarFont(.headline)
                    .foregroundStyle(theme.label.color)
                if plans.contains(where: { $0.regularPrice != nil }) {
                    MidgarRegularPrice(plan.regularPrice ?? plan.displayPrice)
                        .opacity(plan.regularPrice == nil ? 0 : 1)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, theme.spacing.s)
            .padding(.top, theme.spacing.l + theme.spacing.xs)
            .padding(.bottom, theme.spacing.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(MidgarPlanChoiceStyle(isSelected: isSelected))
        .shadow(color: theme.accent.color.opacity(isSelected ? 0.3 : 0), radius: 14, y: 4)
        .overlay(alignment: .top) {
            if let badge = plan.badge {
                badgeView(badge)
                    .alignmentGuide(.top) { $0[VerticalAlignment.center] }
            }
        }
        .focused(focus, equals: .plan(plan.id))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(plan.accessibilityLabel)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func badgeView(_ badge: String) -> some View {
        Text(verbatim: badge)
            .midgarFont(.caption)
            .fontWeight(.bold)
            .textCase(.uppercase)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .modifier(MidgarOnAccentLabel())
            .padding(.horizontal, theme.spacing.s)
            .padding(.vertical, theme.spacing.xxs)
            .background(theme.accent.color, in: Capsule())
            .padding(.horizontal, theme.spacing.xs)
            .allowsHitTesting(false)
    }

    /// How far a badge stands above its tile's top edge.
    private static let badgeRise: CGFloat = 10
}

/// The benefits as their titles, two to a row, where the room under them is wanted for something else, such as the
/// code a television's paywall offers to buy on a phone. At ten feet a benefit's name says enough.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
struct MidgarPaywallFeatureGrid: View {
    let features: [MidgarPaywallFeature]

    @Environment(\.midgarTheme) private var theme
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 44

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: theme.spacing.xl, alignment: .leading), GridItem(.flexible(), alignment: .leading)],
            alignment: .leading,
            spacing: theme.spacing.m
        ) {
            ForEach(features) { feature in
                HStack(spacing: theme.spacing.m) {
                    Image(systemName: feature.symbol)
                        .foregroundStyle(theme.accent.color)
                        .frame(width: iconWidth)
                        .accessibilityHidden(true)
                    Text(verbatim: feature.title)
                        .midgarFont(.body)
                        .foregroundStyle(theme.label.color)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}
