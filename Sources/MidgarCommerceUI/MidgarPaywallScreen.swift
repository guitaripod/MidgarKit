import MidgarCommerce
import MidgarCore
import SwiftUI

/// What a paywall sells and what it says. The one value both the SwiftUI screen and the UIKit host are built from.
public struct MidgarPaywallConfiguration: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        /// An auto-renewable subscription group, sold with `SubscriptionStoreView`.
        case subscriptions(groupID: String)
        /// One-time products, sold with `StoreView`.
        case products(ids: [String])
    }

    public let kind: Kind
    public let links: MidgarPaywallLinks
    public let title: String
    public let subtitle: String?
    public let systemImage: String?

    public init(kind: Kind, links: MidgarPaywallLinks, title: String, subtitle: String? = nil, systemImage: String? = nil) {
        self.kind = kind
        self.links = links
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
    }
}

/// The paywall for a ``MidgarPaywallConfiguration``: ``MidgarPaywall`` for a subscription group, ``MidgarStorefront`` for one-time products.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
public struct MidgarPaywallScreen: View {
    private let configuration: MidgarPaywallConfiguration
    private let store: MidgarStore
    private let placement: MidgarSignal.Placement
    private let trialPolicy: MidgarTrialPolicy
    private let onEvent: @MainActor (MidgarPaywallEvent) -> Void

    /// - Parameters:
    ///   - placement: Where the person opened it from: `settings`, `entry` for a button they pressed to see what is sold, `feature` or `limit` for a locked feature or a used-up allowance they ran into, `moment` for an offer the app made, `onboarding` or `launch` for the first run. The paywall counts itself as shown with it, so the app does not.
    public init(
        configuration: MidgarPaywallConfiguration,
        store: MidgarStore,
        placement: MidgarSignal.Placement,
        trialPolicy: MidgarTrialPolicy = MidgarTrialPolicy(),
        onEvent: @escaping @MainActor (MidgarPaywallEvent) -> Void = { _ in }
    ) {
        self.configuration = configuration
        self.store = store
        self.placement = placement
        self.trialPolicy = trialPolicy
        self.onEvent = onEvent
    }

    @ViewBuilder
    public var body: some View {
        switch configuration.kind {
        case .subscriptions(let groupID):
            MidgarPaywall(
                groupID: groupID,
                store: store,
                placement: placement,
                links: configuration.links,
                title: configuration.title,
                subtitle: configuration.subtitle,
                systemImage: configuration.systemImage,
                trialPolicy: trialPolicy,
                onEvent: onEvent
            )
        case .products(let ids):
            MidgarStorefront(
                productIDs: ids,
                store: store,
                placement: placement,
                links: configuration.links,
                title: configuration.title,
                subtitle: configuration.subtitle,
                systemImage: configuration.systemImage,
                onEvent: onEvent
            )
        }
    }
}
