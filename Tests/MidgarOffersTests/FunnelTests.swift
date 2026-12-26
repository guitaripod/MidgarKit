import Foundation
import Testing
@testable import MidgarCore
@testable import MidgarOffers

/// What becomes of one install while a campaign runs. The numbers of installs add up to 200.
private enum Fate: String, CaseIterable {
    case buys, asksAndLeaves, opens, sees, closes, neverLooks, owns, livesElsewhere, cameLater, isUnsure, hasNoProduct, findsItNoCheaper, isTooOld, staysOffline

    var installs: Int {
        switch self {
        case .buys: 7
        case .asksAndLeaves: 6
        case .opens: 19
        case .sees: 41
        case .closes: 13
        case .neverLooks: 24
        case .owns: 28
        case .livesElsewhere: 9
        case .cameLater: 11
        case .isUnsure: 10
        case .hasNoProduct: 8
        case .findsItNoCheaper: 7
        case .isTooOld: 6
        case .staysOffline: 11
        }
    }

    var person: MidgarOfferPerson {
        switch self {
        case .owns: MidgarOfferPerson(tier: .owner, isKnown: true, owns: ["pro"], country: "FI")
        case .livesElsewhere: MidgarOfferPerson(tier: .free, isKnown: true, country: "JP")
        case .isUnsure: MidgarOfferPerson(tier: .free, isKnown: false, country: "FI")
        default: MidgarOfferPerson(tier: .free, isKnown: true, country: "FI")
        }
    }

    var prices: [String: MidgarOfferQuote] {
        switch self {
        case .hasNoProduct: [Goods.regular: Goods.quote(Goods.regular, 3)]
        case .findsItNoCheaper: [Goods.shelf: Goods.quote(Goods.shelf, 3), Goods.regular: Goods.quote(Goods.regular, 3)]
        default: Goods.prices
        }
    }

    var device: MidgarOfferDevice {
        var device = testDevice
        if self == .isTooOld { device.version = "2.6.9" }
        if self == .cameLater { device.installedAt = testNow.addingTimeInterval(-86_400) }
        return device
    }
}

/// One batch as it left a phone.
private struct Batch: Codable, Equatable {
    struct Event: Codable, Equatable {
        var name: String
        var props: [String: String]
    }

    var version: String
    var events: [Event]
}

/// 200 installs live through one campaign in the code the apps run, and what leaves each of them is kept in `services/offers/test/installs.json`. The counting service's own test counts those batches and must come back with exactly these 200 lives; so nothing between a tap and Libra may miscount.
@MainActor
@Suite struct FunnelTests {
    private static let contract = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appending(path: "../../../../services/offers/test/installs.json").standardizedFileURL

    private struct Contract: Codable, Equatable {
        struct Life: Codable, Equatable {
            var fate: String
            var installs: Int
            var batches: [Batch]
        }

        var campaign: String
        var product: String
        var lives: [Life]
    }

    @Test func twoHundredInstallsTellWhatHappenedToThem() async throws {
        var lives: [Contract.Life] = []
        for fate in Fate.allCases {
            let running = (0..<fate.installs).map { _ in Task { await Self.live(fate) } }
            var told: [[Batch]] = []
            for install in running {
                told.append(await install.value)
            }
            let first = try #require(told.first)
            let other = told.first { $0 != first }
            #expect(other == nil, "\(fate) told different stories, the first being \(first)")
            lives.append(Contract.Life(fate: fate.rawValue, installs: fate.installs, batches: first))
        }
        #expect(lives.reduce(0) { $0 + $1.installs } == 200)
        let now = Contract(campaign: "winter", product: Goods.shelf, lives: lives)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        if ProcessInfo.processInfo.environment["WRITE_OFFER_INSTALLS"] != nil {
            try (encoder.encode(now) + Data("\n".utf8)).write(to: Self.contract)
        }
        let kept = try JSONDecoder().decode(Contract.self, from: Data(contentsOf: Self.contract))
        #expect(kept == now, "what the apps send changed: write services/offers/test/installs.json anew with WRITE_OFFER_INSTALLS=1")
    }

    /// Two days with the app: it is opened, the person does what they do, and it is opened again the day after. Everything is counted by the client the apps count with, which sends when the app is left.
    private static func live(_ fate: Fate) async -> [Batch] {
        let world = World(shop: FakeShop(fate.person))
        world.shop.price(fate.prices)
        world.device = fate.device
        let batches = Outbox(host: world.host)
        world.counter = counter(for: world)
        if fate == .staysOffline {
            world.goSilent()
        } else {
            world.serve([campaignJSON("winter", ["minVersion": "2.7.0"].merging(who(["countries": ["FI", "DE"], "installedBefore": "2026-12-01"])) { $1 })])
        }
        for day in 0..<2 {
            await world.counter?.noteActive()
            let app = world.app()
            await hear(app) { app.memory.runs == day + 1 && (fate == .staysOffline || !app.resolution.verdicts.isEmpty) }
            world.settle()
            _ = await eventually { app.isSettled }
            await act(fate, in: app, of: world)
            await settle(world)
            await world.counter?.flush()
            app.stop()
            world.pass(86_400)
        }
        return batches.taken
    }

    /// Waits for the document, and asks for it again when a busy machine let the first request run out of time.
    private static func hear(_ app: MidgarOffers, _ holds: @MainActor () -> Bool) async {
        for _ in 0..<5 where await !eventually(holds) {
            await app.refresh(force: true)
        }
    }

    private static func act(_ fate: Fate, in app: MidgarOffers, of world: World) async {
        guard [.buys, .asksAndLeaves, .opens, .sees, .closes].contains(fate), let offer = app.offer(at: .ribbon) ?? app.offer(at: .paywall) else {
            return
        }
        let place: MidgarOfferPlace = app.offer(at: .ribbon) == nil ? .paywall : .ribbon
        app.didShow(offer, at: place)
        switch fate {
        case .closes where place == .ribbon:
            app.didClose(offer, at: place)
        case .opens, .asksAndLeaves, .buys:
            app.didOpen(offer, at: place)
            app.didShow(offer, at: .paywall)
        default:
            return
        }
        guard fate == .asksAndLeaves || fate == .buys else {
            return
        }
        world.shop.say(.asked(productID: Goods.shelf))
        guard fate == .buys else {
            return
        }
        world.shop.say(.bought(productID: Goods.shelf))
        world.shop.become(MidgarOfferPerson(tier: .owner, isKnown: true, owns: ["pro"], country: "FI"))
        _ = await eventually { !app.stands(offer) }
    }

    /// Waits until the app has had nothing more to say for a while, also on a machine that is busy with something else.
    private static func settle(_ world: World) async {
        var last = -1
        var quiet = 0
        while quiet < 6 {
            quiet = world.signals.count == last ? quiet + 1 : 0
            last = world.signals.count
            try? await Task.sleep(for: .milliseconds(60))
        }
    }

    /// The client the apps count with, except that a story always waits the shortest time it may.
    private static func counter(for world: World) -> MidgarSignals {
        var policy = MidgarSignalsPolicy.standard
        policy.storyDelay = policy.storyDelay.lowerBound...policy.storyDelay.lowerBound
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [OffersStub.self]
        return MidgarSignals(
            configuration: MidgarHTTPConfiguration(baseURL: URL(string: "https://\(world.host)")!, appID: "flaccy", session: URLSession(configuration: session), userAgent: "Test"),
            config: { MidgarConfig() },
            directory: world.directory,
            appVersion: world.device.version,
            installDate: { [device = world.device] in device.installedAt },
            logger: { _ in },
            policy: policy,
            platform: "ios",
            appStore: MidgarAppStoreLookup { nil },
            now: { [unowned world] in world.now },
            sleep: { _ in try await Task.sleep(for: .seconds(600)) }
        )
    }
}

/// Takes every batch an install sends to the counting service, in the order they left, without the number that is made anew for each.
private final class Outbox: @unchecked Sendable {
    private struct Sent: Decodable {
        struct Event: Decodable {
            var name: String
            var props: [String: String]?
        }

        var events: [Event]
    }

    private let lock = NSLock()
    private var batches: [Batch] = []

    init(host: String) {
        OffersStub.answers.set("\(host)/v1/signals/events") { [weak self] request in
            guard let self, let body = OffersStub.body(of: request), let sent = try? JSONDecoder().decode(Sent.self, from: body) else {
                return (400, "{\"error\":{\"code\":\"x\",\"message\":\"m\"}}")
            }
            let events = sent.events.map { Batch.Event(name: $0.name, props: $0.props ?? [:]) }
            let order = events.sorted { ($0.name, $0.props.description.count, "\($0.props.sorted { $0.key < $1.key })") < ($1.name, $1.props.description.count, "\($1.props.sorted { $0.key < $1.key })") }
            lock.withLock { batches.append(Batch(version: request.value(forHTTPHeaderField: "X-App-Version") ?? "", events: order)) }
            return (200, "{\"accepted\":\(events.count),\"dropped\":0}")
        }
    }

    var taken: [Batch] { lock.withLock { batches } }
}
