import Foundation
import MidgarOffers
import MidgarStage

/// What the portal's second room, the store, holds for this person: their passes, the prices that are theirs, what they can give, and things. A shelf is there only while something lies on it, and a room with nothing in it is never mentioned.
struct StoreRoom: Equatable {
    /// One card on a shelf.
    struct Card: Equatable, Identifiable {
        enum Goods: Equatable {
            /// An offer of the app the person is in.
            case offer(MidgarOffer)
            /// A price in another app, which only that app can name.
            case app(MidgarApp)
        }

        let goods: Goods
        let title: String
        let body: String
        let action: String
        let price: String?
        /// The price without the offer, shown struck through.
        let regular: String?
        let detail: String?
        /// The stars of another app over the whole world, such as "4.5 (37)".
        let stars: String?
        let tint: PortalColor

        var id: String {
            switch goods {
            case .offer(let offer): "offer \(offer.id)"
            case .app(let app): "app \(app.appId)"
            }
        }
    }

    /// The owner's ring, and the next thing to do with their passes.
    struct Passes: Equatable {
        let headline: String
        let body: String
        let note: String?
        /// The words of the button, or nil once every pass is out and no app waits to be picked.
        let action: String?
        let ring: MidgarRingLook
        /// The apps a giver may pick from.
        let rewards: [MidgarApp]
    }

    var passes: Passes?
    var forYou: [Card] = []
    var gifts: [Card] = []
    var things: [Card] = []

    var isEmpty: Bool {
        passes == nil && forYou.isEmpty && gifts.isEmpty && things.isEmpty
    }
}

/// What a tap in the store asks for.
enum StoreRoomWish {
    case offer(MidgarOffer)
    case app(MidgarApp)
    /// Their passes, as a tap on the ring asks for.
    case passes
    /// What the button under the ring says.
    case nextPass
}

/// Everything the room is made from, as the offers, the passes and the catalogue know it.
struct StoreStock: Equatable {
    /// The offers of the app the person is in, the first first.
    var offers: [MidgarOffer] = []
    /// The prices this person gets in other apps.
    var elsewhere: [MidgarOwnerPrice] = []
    var standing = MidgarPassStanding()
    /// The registry slugs of the apps a giver may pick from.
    var rewards: [String] = []

    #if os(tvOS)
    /// A television sells on its paywall alone.
    static let ofThisApp: (@MainActor () -> StoreStock)? = nil
    #else
    /// What the app's own offers and passes hold right now.
    static let ofThisApp: (@MainActor () -> StoreStock)? = {
        let (offers, passes) = (MidgarOffers.shared, MidgarPasses.shared)
        return StoreStock(offers: offers?.stock ?? [], elsewhere: offers?.pricesElsewhere ?? [], standing: passes?.standing ?? MidgarPassStanding(), rewards: passes?.rewards ?? [])
    }
    #endif
}

extension StoreRoom {
    /// - Parameters:
    ///   - catalog: The apps for this device in ranking order.
    ///   - installed: Lowercased bundle ids detected on this device.
    ///   - host: The registry slug of the app the person is in. It is named first when several of their apps earn a price.
    init(_ stock: StoreStock, catalog: [MidgarApp], installed: Set<String>, host: String?, hostName: String, own: MidgarHeroColor) {
        let apps = YourMidgarBuilder.oneRecordPerProduct(catalog, platform: .current)
        let facts = PassAppFacts(apps)
        for offer in stock.offers {
            let card = Card(offer)
            switch offer.deal {
            case .shelf: forYou.append(card)
            case .gift: gifts.append(card)
            case .link: things.append(card)
            case .unknown: break
            }
        }
        forYou += stock.elsewhere.compactMap { price in
            guard let app = facts.apps[price.app], app.runsOnThisDevice, let because = Self.name(among: price.because, host: host, facts) else { return nil }
            return Card(app, because: because, isInstalled: installed.contains(app.bundleId.lowercased()))
        }
        if stock.standing.isWorthShowing {
            passes = Passes(stock.standing, rewards: stock.rewards.compactMap { facts.apps[$0] }, app: hostName, own: own, facts: facts)
        }
    }

    private static func name(among slugs: [String], host: String?, _ facts: PassAppFacts) -> String? {
        let known = slugs.filter { facts.apps[$0] != nil }
        return (known.first { $0 == host } ?? known.first).flatMap(facts.name)
    }
}

extension StoreRoom.Card {
    /// The whole card as VoiceOver says it.
    var spoken: String {
        [title, body, price, regular.map(StoreStrings.regularPrice), stars, detail, action].compactMap { $0 }.joined(separator: ", ")
    }

    init(_ offer: MidgarOffer) {
        self.init(
            goods: .offer(offer), title: offer.title, body: offer.body, action: offer.action, price: offer.price?.displayPrice, regular: offer.regular?.displayPrice,
            detail: offer.detail, stars: nil, tint: PortalColor(hex: offer.look.tint)
        )
    }

    init(_ app: MidgarApp, because owned: String, isInstalled: Bool) {
        self.init(
            goods: .app(app), title: app.shortName, body: StoreStrings.costsLess(owning: owned), action: isInstalled ? MidgarStrings.open : MidgarStrings.view,
            price: nil, regular: nil, detail: app.ratingLabel == nil ? app.genre : nil, stars: app.ratingLabel, tint: PortalColor(hex: app.accentHex)
        )
    }
}

extension StoreRoom.Passes {
    init(_ standing: MidgarPassStanding, rewards: [MidgarApp], app: String, own: MidgarHeroColor, facts: PassAppFacts) {
        let page = PassPage(standing, app: app, own: own, isAfterPurchase: false, facts: facts)
        self.init(
            headline: page.headline, body: page.body, note: page.note,
            action: page.ready != nil ? PassStrings.pick : page.canSend ? PassStrings.send : nil,
            ring: page.ring, rewards: rewards
        )
    }
}

extension PortalColor {
    /// Whether black letters can be read better on the colour than white ones.
    var isPale: Bool {
        func light(_ part: CGFloat) -> CGFloat { part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4) }
        return 0.2126 * light(r) + 0.7152 * light(g) + 0.0722 * light(b) > 0.32
    }
}

/// Every word of the store that is not part of a campaign, looked up in the package's own string catalog.
enum StoreStrings {
    static var title: String {
        String(localized: "Store", bundle: .module, comment: "Title of the room with offers, passes and gifts inside the Midgar portal, and the button that opens it")
    }

    static var apps: String {
        String(localized: "Apps", bundle: .module, comment: "Button that leads from the store back to the room with all of the apps")
    }

    static var forYou: String {
        String(localized: "For you", bundle: .module, comment: "Heading above prices that are meant for the person reading, because of what they own")
    }

    static var gifts: String {
        String(localized: "Gifts", bundle: .module, comment: "Heading above what the person can give to a friend")
    }

    static var things: String {
        String(localized: "Things", bundle: .module, comment: "Heading above objects such as a print, and pages about them")
    }

    static func costsLess(owning app: String) -> String {
        String(localized: "You have \(app), so it costs you less.", bundle: .module, comment: "Under the name of another app in the store: the person gets a lower price in it. The placeholder is the app they have already")
    }

    static func regularPrice(_ price: String) -> String {
        String(localized: "Regular price \(price)", bundle: .module, comment: "What VoiceOver says for a price that is struck through")
    }
}
