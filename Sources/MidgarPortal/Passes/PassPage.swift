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
    /// The line under the headline: how many friends kept the app, in words beside the ring that shows it, or how many passes are left where the friends are the news.
    let note: String?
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
        let friends = standing.kept > 0 ? PassStrings.kept(standing.kept) : nil
        let passes = standing.left == 0 ? PassStrings.allOut : isAfterPurchase ? PassStrings.comesWith(standing.left) : PassStrings.toGive(standing.left)
        let isNews = friends != nil && !isAfterPurchase && (standing.left == 0 || !standing.ready.isEmpty)
        headline = isNews ? friends ?? passes : passes
        note = isNews ? passes : friends
        body = standing.days > 0 ? PassStrings.promise(app, for: days) : ""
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

    /// The passes in one short line: an app that waits to be picked before how many are left.
    static func summary(_ standing: MidgarPassStanding) -> String {
        if !standing.ready.isEmpty { return PassStrings.pick }
        return standing.left > 0 ? PassStrings.left(standing.left) : PassStrings.allOut
    }

    /// What the ring beside ``summary(_:)`` shows, in words.
    static func summaryTallies(_ standing: MidgarPassStanding) -> [String] {
        standing.kept > 0 ? [PassStrings.kept(standing.kept)] : []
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

    /// ``known`` as it was when first asked for, for a place drawn again and again. Reading the catalogue takes a file.
    static let remembered = known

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
    /// The name under the app's icon, in the letters the catalogue writes it with.
    static var name: String {
        let info = Bundle.main.object(forInfoDictionaryKey:)
        let name = info("CFBundleDisplayName") as? String ?? info("CFBundleName") as? String ?? ProcessInfo.processInfo.processName
        guard let known = MidgarPasses.shared.flatMap({ PassAppFacts.remembered.name($0.slug) }), known.caseInsensitiveCompare(name) == .orderedSame else {
            return name
        }
        return known
    }

    static var color: MidgarHeroColor {
        let accent = MidgarTheme.current.accent.dark
        return MidgarHeroColor(red: accent.red, green: accent.green, blue: accent.blue)
    }
}
