import MidgarStage
import MidgarUI
import SwiftUI

/// One benefit row of a paywall: a symbol, a title and an optional line of detail. The app supplies the words, already localized.
public struct MidgarPaywallFeature: Sendable, Equatable, Identifiable {
    public let symbol: String
    public let title: String
    public let detail: String?
    /// The id of the card on the paywall's stage hero that shows this benefit. With one, the paywall tours its
    /// benefits (``MidgarPaywallHero/isTour``).
    public let card: String?

    public var id: String { symbol + "|" + title }

    public init(symbol: String, title: String, detail: String? = nil, card: String? = nil) {
        self.symbol = symbol
        self.title = title
        self.detail = detail
        self.card = card
    }
}

/// The picture at the top of a paywall.
public enum MidgarPaywallArtwork: Sendable {
    /// An SF Symbol in the accent.
    case symbol(String)
    /// An image the app draws, shown in a rounded frame.
    case image(Image)
    /// An SF Symbol that turns into a lightly blurred picture with the symbol over it once `load` returns one, such as the picture the customer was stopped at. A picture that never arrives leaves the symbol alone, as if none had been asked for. `load` runs on the main actor when the paywall appears.
    case picture(symbol: String, load: @Sendable @MainActor () async -> Image?)
    /// A moving hero drawn with Metal: the app's own pictures hung in light.
    case stage(MidgarPaywallStage)

    var isSymbolOnly: Bool {
        if case .symbol = self {
            return true
        }
        return false
    }
}

/// A moving hero for the top of a paywall (`MidgarHero`): the app's look and the pictures it hangs, such as the
/// customer's own covers or the flags they have learned. The hero pulses when a plan is chosen and celebrates a
/// purchase, and the paywall then reports that purchase a moment later, so the celebration is seen before the app
/// closes the paywall.
public struct MidgarPaywallStage: Sendable {
    public let look: MidgarHeroLook
    /// The pictures to hang. Runs on the main actor when the paywall appears; none leaves the light alone.
    public let cards: @Sendable @MainActor () async -> [MidgarHeroCard]

    public init(look: MidgarHeroLook, cards: @escaping @Sendable @MainActor () async -> [MidgarHeroCard] = { [] }) {
        self.look = look
        self.cards = cards
    }
}

/// What the app says at the top of a plan paywall: the picture, the headline, the subtitle and the benefit rows, and a note the plans carry.
public struct MidgarPaywallHero: Sendable {
    public let title: String
    public let subtitle: String?
    public let artwork: MidgarPaywallArtwork?
    public let features: [MidgarPaywallFeature]
    /// A line in small type under the plans, beside the choice it speaks to, such as what the customer has already made of the app. It sits below the plans so a long one never pushes them out of the first screenful.
    public let note: String?

    public init(title: String, subtitle: String? = nil, artwork: MidgarPaywallArtwork? = nil, features: [MidgarPaywallFeature] = [], note: String? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.artwork = artwork
        self.features = features
        self.note = note
    }

    /// Whether the paywall tours its benefits: a stage hero whose cards each show one, named by
    /// ``MidgarPaywallFeature/card``. In one column the hero's hand then moves from benefit to benefit with one
    /// line under the headline that names the card in front, the plans stand side by side right under it with the
    /// price on the purchase button, and the full list of benefits follows the plans. In two columns the rows stay
    /// beside the hero and the one in front is marked. Hang the cards in the order of the benefits.
    public var isTour: Bool {
        guard case .stage = artwork else { return false }
        return features.contains { $0.card != nil }
    }

    /// The benefits that have a card, in order.
    var tourStops: [MidgarPaywallFeature] {
        features.filter { $0.card != nil }
    }
}

/// What a plan paywall sells and what it says. The one value ``MidgarPlanPaywall`` and the UIKit host are built from.
public struct MidgarPlanPaywallConfiguration: Sendable {
    /// The subscriptions and one-time products to sell, in display order. Each must be one of the store's configured products. A product that is an auto-renewable subscription is sold as a subscription, any other as a one-time purchase.
    public let productIDs: [String]
    public let links: MidgarPaywallLinks
    public let hero: MidgarPaywallHero
    /// The plan that opens selected. Without one, the first plan with a free trial the customer may use, else the first subscription.
    public let featuredProductID: String?
    /// The accent of this paywall. Without one, the theme's accent.
    public let accent: MidgarColor?
    /// Whether the app posts a reminder before a free trial ends. The trial timeline shows the reminder step only when this is true, so set it false when the app does not post one. tvOS never shows the step, because it has no notifications to post.
    public let promisesTrialReminder: Bool
    /// Colors of a gradient drawn from the top leading corner to the bottom trailing one over the theme's background, behind the whole paywall, the pinned purchase bar included. Empty draws the plain background.
    public let backdrop: [MidgarColor]
    /// The names the picker shows, by product id, in place of the store's display names. A product without an entry keeps its display name. The comparison caption uses them too.
    public let planNames: [String: String]
    /// A sentence the app adds to the offer line of a one-time product, such as where the purchase works.
    public let oneTimeNote: String?
    /// Whether the customer owns something the store cannot see, such as an earlier paid version of the app. Asked after a restore found nothing in the store: a true answer makes the outcome ``MidgarPaywallEvent/restored`` instead of ``MidgarPaywallEvent/nothingToRestore``.
    public let ownsPurchaseOutsideStore: (@Sendable @MainActor () async -> Bool)?
    /// Whether the footer offers to redeem an offer code. Turn it on where the platform has the App Store's redemption sheet (iOS, visionOS and macOS).
    public let offersCodeRedemption: Bool
    /// A code to scan that buys on the customer's iPhone, drawn beside the plans on tvOS and ignored elsewhere. The paywall then watches for the purchase to arrive from the phone.
    public let phoneHandoff: MidgarPhoneHandoff?
    /// How the paywall is laid out on an Apple TV.
    public let televisionLayout: MidgarPaywallTelevisionLayout

    public init(
        productIDs: [String],
        links: MidgarPaywallLinks,
        hero: MidgarPaywallHero,
        featuredProductID: String? = nil,
        accent: MidgarColor? = nil,
        promisesTrialReminder: Bool = true,
        backdrop: [MidgarColor] = [],
        planNames: [String: String] = [:],
        oneTimeNote: String? = nil,
        offersCodeRedemption: Bool = false,
        ownsPurchaseOutsideStore: (@Sendable @MainActor () async -> Bool)? = nil,
        phoneHandoff: MidgarPhoneHandoff? = nil,
        televisionLayout: MidgarPaywallTelevisionLayout = .columns
    ) {
        self.productIDs = productIDs
        self.links = links
        self.hero = hero
        self.featuredProductID = featuredProductID
        self.accent = accent
        self.promisesTrialReminder = promisesTrialReminder
        self.backdrop = backdrop
        self.planNames = planNames
        self.oneTimeNote = oneTimeNote
        self.offersCodeRedemption = offersCodeRedemption
        self.ownsPurchaseOutsideStore = ownsPurchaseOutsideStore
        self.phoneHandoff = phoneHandoff
        self.televisionLayout = televisionLayout
    }

    /// Whether this paywall stands over the app's picture on a television.
    var isTelevisionScene: Bool {
        #if os(tvOS)
        televisionLayout == .scene
        #else
        false
        #endif
    }

    var showsTrialReminder: Bool {
        #if os(tvOS)
        false
        #else
        promisesTrialReminder
        #endif
    }
}

/// A button that leaves the paywall, for a platform whose paywall has no close control of its own, such as the Apple TV remote's missing close button. It sits with Restore Purchases.
public struct MidgarPaywallDismissButton: Sendable {
    public let title: String
    public let action: @MainActor @Sendable () -> Void

    public init(title: String, action: @escaping @MainActor @Sendable () -> Void) {
        self.title = title
        self.action = action
    }
}
