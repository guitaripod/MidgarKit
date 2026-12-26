import MidgarOffersUI
import MidgarUI
import SwiftUI

/// The part of a paywall App Review looks for first: what each plan costs and its period from StoreKit, the auto-renew terms, Terms of Use, Privacy Policy and Restore Purchases. It sits outside the scrolling StoreKit view so it is always on screen.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
struct MidgarPaywallFooter: View {
    let planLines: [MidgarPlanLine]
    let showsAutoRenew: Bool
    /// Restore Purchases, Redeem Code and the dismiss button.
    var showsActions = true
    /// Terms of Use and Privacy Policy.
    var showsLinks = true
    let links: MidgarPaywallLinks
    let isRestoring: Bool
    let restore: () -> Void
    var redeem: (() -> Void)?
    var dismiss: MidgarPaywallDismissButton?
    var drawsBackground = true
    var focus: FocusState<MidgarPaywallFocus?>.Binding?

    @Environment(\.midgarTheme) private var theme
    @Environment(\.midgarShowsOffer) private var showsOffer

    var body: some View {
        VStack(spacing: theme.spacing.s) {
            ForEach(planLines) { line in
                planRow(line)
            }
            if showsAutoRenew {
                Text(MidgarCommerceUIStrings.autoRenewTerms)
                    .midgarFont(.caption)
                    .foregroundStyle(theme.secondaryLabel.color)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if showsActions || showsLinks {
                actions
            }
        }
        .padding(.horizontal, theme.spacing.l)
        .padding(.vertical, theme.spacing.m)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(drawsBackground ? theme.background.color : .clear)
    }

    private func planRow(_ line: MidgarPlanLine) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: theme.spacing.s) {
            Text(verbatim: line.name)
                .midgarFont(.footnote)
                .fontWeight(.semibold)
                .foregroundStyle(theme.label.color)
            Spacer(minLength: theme.spacing.s)
            Text(verbatim: line.text)
                .midgarFont(.footnote)
                .foregroundStyle(theme.secondaryLabel.color)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: theme.spacing.l) {
                shownLinks
                shownAccountActions
            }
            VStack(spacing: theme.spacing.s) {
                HStack(spacing: theme.spacing.l) {
                    shownLinks
                }
                HStack(spacing: theme.spacing.l) {
                    shownAccountActions
                }
            }
            VStack(spacing: theme.spacing.s) {
                shownLinks
                shownAccountActions
            }
        }
        .midgarFont(.footnote)
        .foregroundStyle(theme.accent.color)
    }

    @ViewBuilder
    private var shownLinks: some View {
        if showsLinks {
            legalLinks
        }
    }

    @ViewBuilder
    private var shownAccountActions: some View {
        if showsActions {
            accountActions
        }
    }

    @ViewBuilder
    private var accountActions: some View {
        if let redeem {
            Button(action: redeem) { Text(MidgarCommerceUIStrings.redeemCode).midgarFooterTarget() }
                .midgarFooterLinkStyle()
        }
        Button {
            guard !isRestoring else { return }
            restore()
        } label: {
            if isRestoring {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel(MidgarCommerceUIStrings.restoring)
            } else {
                Text(showsOffer ? MidgarPlanOffer.alreadyHaveIt : MidgarCommerceUIStrings.restorePurchases)
                    .midgarFooterTarget()
            }
        }
        .midgarFooterLinkStyle()
        .modifier(MidgarRestoreFocus(focus: focus))
        if let dismiss {
            Button(action: dismiss.action) { Text(dismiss.title).midgarFooterTarget() }
                .midgarFooterLinkStyle()
                .foregroundStyle(theme.secondaryLabel.color)
                .modifier(MidgarDismissFocus(focus: focus))
        }
    }

    /// Terms of Use and Privacy Policy with their addresses in one line, for a television, which opens no web page.
    static func addresses(of links: MidgarPaywallLinks) -> String {
        "\(MidgarCommerceUIStrings.termsOfUse): \(address(of: links.termsOfUse)) · \(MidgarCommerceUIStrings.privacyPolicy): \(address(of: links.privacyPolicy))"
    }

    /// The address a person types, without the scheme.
    private static func address(of url: URL) -> String {
        let text = url.absoluteString
        return text.replacingOccurrences(of: "^https?://", with: "", options: .regularExpression)
    }

    /// Terms of Use and Privacy Policy as links. tvOS cannot open a web page, so it states the addresses.
    @ViewBuilder
    private var legalLinks: some View {
        #if os(tvOS)
        Text(verbatim: "\(MidgarCommerceUIStrings.termsOfUse): \(Self.address(of: links.termsOfUse))")
        Text(verbatim: "\(MidgarCommerceUIStrings.privacyPolicy): \(Self.address(of: links.privacyPolicy))")
        #else
        Link(destination: links.termsOfUse) { Text(MidgarCommerceUIStrings.termsOfUse).midgarFooterTarget() }
            .midgarFooterLinkStyle()
        Link(destination: links.privacyPolicy) { Text(MidgarCommerceUIStrings.privacyPolicy).midgarFooterTarget() }
            .midgarFooterLinkStyle()
        #endif
    }
}

/// The paywall's footer links as buttons: plain text elsewhere, and on the television a platter the remote can see.
private extension View {
    /// Room for a look and a pinch around a footer link on Vision Pro, lit as a capsule while it is looked at; the text as it is everywhere else.
    @ViewBuilder
    func midgarFooterTarget() -> some View {
        #if os(visionOS)
        padding(.horizontal, 12)
            .frame(minHeight: 44)
            .contentShape(Capsule())
            .contentShape(.hoverEffect, Capsule())
        #else
        self
        #endif
    }

    @ViewBuilder
    func midgarFooterLinkStyle() -> some View {
        #if os(tvOS)
        buttonStyle(MidgarFooterLinkStyle())
        #else
        buttonStyle(.plain)
        #endif
    }
}

/// A footer link under the remote's focus: a soft platter and the slightest lift, so Restore Purchases and Not now
/// answer the focus engine the way every other control on the television does.
struct MidgarFooterLinkStyle: ButtonStyle {
    @Environment(\.isFocused) private var isFocused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(.white.opacity(isFocused ? 0.22 : 0)))
            .scaleEffect(configuration.isPressed ? 0.98 : (isFocused ? 1.04 : 1))
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

/// Marks Restore Purchases as a focus target when the paywall tracks focus (tvOS), and does nothing otherwise.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
private struct MidgarRestoreFocus: ViewModifier {
    let focus: FocusState<MidgarPaywallFocus?>.Binding?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let focus {
            content.focused(focus, equals: .restore)
        } else {
            content
        }
    }
}

/// Marks the dismiss button as a focus target when the paywall tracks focus (tvOS), and does nothing otherwise.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
private struct MidgarDismissFocus: ViewModifier {
    let focus: FocusState<MidgarPaywallFocus?>.Binding?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let focus {
            content.focused(focus, equals: .dismiss)
        } else {
            content
        }
    }
}

/// Whether an offer lowers a price on this paywall. The footer then asks whoever has it already not to pay again, in the place where it otherwise says Restore Purchases.
private struct MidgarShowsOfferKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var midgarShowsOffer: Bool {
        get { self[MidgarShowsOfferKey.self] }
        set { self[MidgarShowsOfferKey.self] = newValue }
    }
}
