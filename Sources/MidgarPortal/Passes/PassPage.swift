import Foundation
import MidgarCore
import MidgarOffers
import MidgarStage
import MidgarUI

/// What the owner's page says, worked out from their passes alone, so UIKit and AppKit say the same.
struct PassPage: Equatable {
    struct Row: Equatable, Identifiable {
        let id: String
        let name: String
        let line: String
        /// The link, while the pass can be sent again or taken back.
        let link: URL?
        let isWaiting: Bool
        let isReady: Bool
    }

    let headline: String
    let body: String
    /// How many friends kept the app, in words beside the ring that shows it.
    let kept: String?
    let canSend: Bool
    /// The pass an app may be picked for.
    let ready: String?
    let rows: [Row]
    let ring: MidgarRingLook

    /// - Parameters:
    ///   - app: The name of the app that is passed on.
    ///   - isAfterPurchase: Whether the person bought it a moment ago.
    ///   - facts: What is known of the other apps, for a reward's name and colour.
    init(_ standing: MidgarPassStanding, app: String, own: MidgarHeroColor, isAfterPurchase: Bool, facts: PassAppFacts, locale: Locale = .autoupdatingCurrent) {
        let days = Self.days(standing.days, locale)
        headline = isAfterPurchase && standing.left > 0 ? PassStrings.comesWith(standing.left) : standing.left > 0 ? PassStrings.toGive(standing.left) : PassStrings.allOut
        body = standing.days > 0 ? PassStrings.promise(app, for: days) : ""
        kept = standing.kept > 0 ? PassStrings.kept(standing.kept) : nil
        canSend = standing.left > 0
        ready = standing.ready.first?.id
        rows = standing.passes.map { pass in
            Row(
                id: pass.id, name: pass.label ?? PassStrings.aFriend, line: Self.line(pass, facts, locale),
                link: pass.state == .sent ? pass.link : nil, isWaiting: pass.state == .sent, isReady: pass.state == .ready
            )
        }
        ring = Self.ring(standing, own: own, facts)
    }

    /// The owner's strand and one for each friend who kept the app, the first friend first. A friend's strand has the colour of the app it brought, once one was picked.
    static func ring(_ standing: MidgarPassStanding, own: MidgarHeroColor, _ facts: PassAppFacts) -> MidgarRingLook {
        let friends = standing.passes.filter(\.isKept).reversed().enumerated().map { index, pass in
            pass.reward.flatMap(facts.color) ?? MidgarRingLook.friendColors[index % MidgarRingLook.friendColors.count]
        }
        return MidgarRingLook(own: own, friends: friends, hasRoom: standing.left > 0)
    }

    private static func line(_ pass: MidgarPass, _ facts: PassAppFacts, _ locale: Locale) -> String {
        switch pass.state {
        case .sent: PassStrings.isWaiting
        case .used: pass.endsAt.map { PassStrings.isTheirs(until: day($0, locale)) } ?? PassStrings.isOver
        case .over: PassStrings.isOver
        case .bought: pass.readyAt.map { PassStrings.isKept(until: day($0, locale)) } ?? PassStrings.isReady
        case .ready: PassStrings.isReady
        case .picked: PassStrings.isPicked(pass.reward.flatMap(facts.name) ?? "")
        case .returned: PassStrings.isBack
        case .closed: PassStrings.isEnded
        }
    }

    /// A day as people say it, with the year only when it is another one.
    static func day(_ date: Date, _ locale: Locale = .autoupdatingCurrent) -> String {
        let isThisYear = Calendar.autoupdatingCurrent.isDate(date, equalTo: Date(), toGranularity: .year)
        let style = Date.FormatStyle(locale: locale).day().month(.wide)
        return date.formatted(isThisYear ? style : style.year())
    }

    /// A length of time in the reader's words, such as "30 days".
    static func days(_ days: Int, _ locale: Locale = .autoupdatingCurrent) -> String {
        Duration.seconds(days * 86_400).formatted(.units(allowed: [.days], width: .wide).locale(locale))
    }
}

/// What the catalogue knows of the apps a pass is about, by registry slug.
struct PassAppFacts: Equatable {
    let apps: [String: MidgarApp]

    init(_ apps: [MidgarApp]) {
        self.apps = Dictionary(apps.compactMap { app in app.slug.map { ($0, app) } }) { first, second in first.runsOnThisDevice ? first : second }
    }

    /// The last catalogue on disk, or the one in the package.
    static var known: PassAppFacts {
        let cached = CatalogService(session: .midgar).cachedSnapshot()
        let known = PassAppFacts(CatalogService.bundledApps())
        return PassAppFacts(known.apps.merging(PassAppFacts(cached).apps) { $1 }.map(\.value))
    }

    func name(_ slug: String) -> String? {
        apps[slug]?.shortName
    }

    func color(_ slug: String) -> MidgarHeroColor? {
        midgarRGBA(hex: apps[slug]?.accentHex).map { MidgarHeroColor(red: Double($0.r), green: Double($0.g), blue: Double($0.b)) }
    }
}

/// The app that shows these pages.
@MainActor
enum PassHost {
    static var name: String {
        let info = Bundle.main.object(forInfoDictionaryKey:)
        return info("CFBundleDisplayName") as? String ?? info("CFBundleName") as? String ?? ProcessInfo.processInfo.processName
    }

    static var color: MidgarHeroColor {
        let accent = MidgarTheme.current.accent.dark
        return MidgarHeroColor(red: accent.red, green: accent.green, blue: accent.blue)
    }
}
