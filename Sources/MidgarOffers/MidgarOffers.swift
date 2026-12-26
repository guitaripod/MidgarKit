import Foundation
import MidgarCore

/// The offers of one app: it keeps the signed document up to date, decides on the device what this person is offered, remembers what they saw, and counts how far each offer gets.
///
/// Make it once at launch with ``configure(slug:shop:)``. A place asks ``offer(at:)`` what to show, listens to ``changes()``, and says what happened with ``didShow(_:at:)``, ``didOpen(_:at:)`` and ``didClose(_:at:)``. Buying needs no call: the app's store tells the offers itself (``MidgarOffersShopEvent``).
///
/// Nothing here starts, stops or changes a campaign. Only Marcus does, from Libra.
@MainActor
public final class MidgarOffers {
    /// The instance ``configure(slug:shop:)`` made. The Kit's own screens read it, so an app hands it to none of them.
    public internal(set) static var shared: MidgarOffers?

    /// Posted on the main thread each time what may be shown has changed. The same news as ``changes()``, for a screen that listens before the offers are configured.
    public nonisolated static let didChange = Notification.Name("MidgarOffersDidChange")

    /// Everything around the offers that a test replaces.
    struct Surroundings: Sendable {
        var device: @Sendable () -> MidgarOfferDevice = { .current }
        var now: @Sendable () -> Date = { Date() }
        var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
        var signal: @Sendable (MidgarSignal) async -> Void = { await MidgarSignals.shared?.send($0) }
        var isTestInstall: @Sendable () async -> Bool = { await MidgarTestInstall.shared.isTest() }
        var open: @Sendable (String) throws -> Data = { try MidgarSignedDocument(type: MidgarOffersClient.documentType, keys: MidgarOffersKeys.pinned).open($0) }
        var directory: URL = MidgarStateFile.defaultDirectory
        /// The defaults that hold the lowest version accepted and the drafts switch; the Kit's own and the app's when nil.
        var suite: String?
        var logger: @Sendable (String) -> Void = { MidgarLog.notice($0, category: .config) }
        var followsForeground = true
    }

    /// The store and the ledger get this long after launch to say who the person is. An offer held back because that is not known counts as a fault only after it.
    static let settling: Duration = .seconds(30)
    /// A first run ends with the app's process, and is one only on an app installed this recently, so an update is never taken for it.
    static let newInstall: TimeInterval = 86_400
    static let draftsKey = "midgar.offers.drafts"

    public let slug: String
    let shop: any MidgarOffersShop
    let surroundings: Surroundings
    private let client: MidgarOffersClient
    private let notebook: MidgarOffersNotebook

    private(set) var document: MidgarOffersDocument?
    private(set) var resolution = MidgarOffersResolution()
    private(set) var memory = MidgarOffersMemory()
    private(set) var isTestInstall = false
    private var person: MidgarOfferPerson?
    private var quotes: [String: MidgarOfferQuote]?
    private var hadRibbon = false
    private(set) var isSettled = false
    private var shownThisRun: Set<String> = []
    private var openedThisRun: [String: MidgarOfferPlace] = [:]
    private var told: Set<String> = []
    private var evaluation: Task<Void, Never>?
    private var isOutdated = false
    private var switchedOff: Set<String> = []
    private var listeners: [UUID: AsyncStream<Void>.Continuation] = [:]
    private var running: [Task<Void, Never>] = []
    private var foreground: MidgarForegroundObserver?
    private var lent: MidgarPasses?

    /// Creates the app's offers, makes them ``shared`` and starts them.
    ///
    /// The offers are the same for everyone and the phone picks its own, so they are asked for without the Midgar ID: they come before there is one, and nobody learns who asked.
    ///
    /// - Parameters:
    ///   - slug: The app's registry slug.
    ///   - shop: The app's `MidgarStore`. Nil in a launch that has none, such as a test's or one staged for pictures: it has no offers either, unless it rehearses one.
    ///   - alsoOwns: The entitlements this person has for good that the store knows nothing of, for an app that was sold before it had one. Nil while that cannot be told, and then nothing is offered. Leave it out in an app whose store knows everything.
    @discardableResult
    public static func configure(slug: String, shop: (any MidgarOffersShop)?, alsoOwns: (@Sendable () async -> Set<String>?)? = nil) -> MidgarOffers? {
        guard let sold = shop ?? emptyShop else {
            return nil
        }
        let http = MidgarHTTPClient(configuration: MidgarHTTPConfiguration(appID: slug))
        let (shop, surroundings) = stage(slug, alsoOwns.map { MidgarOffersWiderShop(store: sold, alsoOwns: $0) } ?? sold)
        let offers = MidgarOffers(slug: slug, http: http, shop: shop, surroundings: surroundings)
        shared?.stop()
        shared = offers
        offers.lendPasses(of: sold)
        offers.start()
        return offers
    }

    /// Gives the app's owners their passes, and everyone the gifts they gave and were given. A store that cannot say who is asking has neither.
    private func lendPasses(of store: any MidgarOffersShop) {
        #if DEBUG
        if let rehearsal = MidgarPassesRehearsal(slug: slug) {
            MidgarGifts.shared = MidgarGiftsRehearsal(slug: slug).gifts
            return follow(rehearsal.passes)
        }
        #endif
        guard let store = store as? any MidgarPassesShop else {
            return
        }
        follow(MidgarPasses(
            slug: slug, service: MidgarPassesClient(slug: slug, shop: store), shop: shop, refreshShop: { await store.refresh() },
            terms: { [weak self] in self?.passes }, surroundings: surroundings
        ))
        MidgarGifts.shared = MidgarGifts(
            slug: slug, service: MidgarGiftsClient(slug: slug, shop: store), shop: shop, pay: { await store.buyGift($0) },
            refreshShop: { await store.refresh() }, surroundings: surroundings
        )
    }

    /// Keeps the passes up to date together with the offers.
    func follow(_ passes: MidgarPasses) {
        MidgarPasses.shared?.stop()
        MidgarPasses.shared = passes
        lent = passes
        passes.start()
    }

    /// Whether this Debug launch rehearses a campaign (`MIDGAR_OFFERS_REHEARSAL`). A launch staged for screenshots shows no offer unless it does.
    public nonisolated static var isRehearsing: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment[MidgarOffersRehearsal.key] != nil
        #else
        false
        #endif
    }

    /// The store of a staged launch that rehearses: it sells nothing, and the rehearsal makes up the prices.
    private static var emptyShop: (any MidgarOffersShop)? {
        #if DEBUG
        isRehearsing ? MidgarOffersRehearsal.EmptyShop() : nil
        #else
        nil
        #endif
    }

    /// The store and the world the offers run in: the real ones, or in a Debug launch that asks for it a rehearsal's.
    private static func stage(_ slug: String, _ shop: any MidgarOffersShop) -> (any MidgarOffersShop, Surroundings) {
        #if DEBUG
        if let rehearsal = MidgarOffersRehearsal(slug: slug, shop: shop) {
            return (rehearsal.shop, rehearsal.surroundings)
        }
        #endif
        return (shop, Surroundings())
    }

    init(slug: String, http: MidgarHTTPClient, shop: any MidgarOffersShop, surroundings: Surroundings) {
        self.slug = slug
        self.shop = shop
        self.surroundings = surroundings
        client = MidgarOffersClient(
            slug: slug,
            http: http,
            open: surroundings.open,
            directory: surroundings.directory,
            floorDefaults: surroundings.suite.flatMap(UserDefaults.init),
            now: surroundings.now,
            logger: surroundings.logger
        )
        notebook = MidgarOffersNotebook(directory: surroundings.directory, slug: slug)
    }

    /// Reads what is on disk, asks the service, and follows the store and the app's returns to the front from then on.
    func start() {
        guard running.isEmpty else {
            return
        }
        running.append(Task { [weak self] in await self?.begin() })
        if surroundings.followsForeground {
            foreground = MidgarForegroundObserver { [weak self] in
                Task { await self?.refresh() }
            }
        }
    }

    func stop() {
        running.forEach { $0.cancel() }
        running = []
        foreground = nil
        listeners.values.forEach { $0.finish() }
        listeners = [:]
    }

    private func begin() async {
        memory = await notebook.read()
        memory.runs += 1
        isTestInstall = await surroundings.isTestInstall()
        document = await client.cached(channel)
        remember()
        let events = await shop.offerEvents()
        running.append(Task { [weak self] in
            for await event in events {
                self?.take(event)
            }
        })
        running.append(Task { [weak self, sleep = surroundings.sleep] in
            try? await sleep(Self.settling)
            self?.settle()
        })
        await evaluate()
        await refresh()
    }

    /// Asks the service for the current offers, at most every 15 minutes unless forced, and decides anew.
    public func refresh(force: Bool = false) async {
        if let answer = await client.refresh(channel, force: force) {
            document = answer.document
            if answer.isFresh {
                memory.heardAt = surroundings.now()
                remember()
            }
        }
        await evaluate()
        await lent?.refresh(force: force)
    }

    private func settle() {
        isSettled = true
        report()
    }

    // MARK: What to show

    /// The offer for a place, or nil when there is none for this person right now.
    public func offer(at place: MidgarOfferPlace) -> MidgarOffer? {
        resolution.shown[place]
    }

    /// Everything that lies on this app's own shelves in the store, the first first.
    public var stock: [MidgarOffer] {
        resolution.stock
    }

    /// The prices this person gets in other apps because they own this one or another of mine. Empty until it is known who they are.
    public var pricesElsewhere: [MidgarOwnerPrice] {
        resolution.elsewhere
    }

    /// Opens the app's paywall for an offer that was tapped in a place of the Kit's own, such as the store. `MidgarOfferRibbon` keeps here what its app gave it, and an app without a ribbon sets it.
    public static var openPlans: (@MainActor (MidgarOffer) -> Void)?

    /// Whether an offer that is on screen may stay there. False once he stopped the campaign or the person has the thing: the place then withdraws it without a word.
    public func stands(_ offer: MidgarOffer) -> Bool {
        resolution.standing[offer.id] != nil
    }

    /// What this app's owners may pass on, or nil while passes are switched off.
    public var passes: MidgarPassTerms? {
        document?.passes
    }

    /// Whether he switched off a discount that is part of the app's own code, by the name the registry gives it.
    public func isOff(_ codeOffer: String) -> Bool {
        document?.off.contains(codeOffer) ?? false
    }

    /// Whether a ribbon was out in this run of the app. The app's own asks, a sheet with an offer or a request for a rating, then wait for another run: one ask is enough. The Kit's own policies keep to it by themselves.
    public nonisolated static var hasSpokenUp: Bool {
        spoken.isRaised
    }

    private nonisolated static let spoken = MidgarOffersFlag()

    /// One element each time what may be shown has changed.
    public func changes() -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        let id = UUID()
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.listeners[id] = nil }
        }
        return stream
    }

    // MARK: What happened

    /// The offer is on screen. Say it each time it appears; one place counts once per run of the app.
    public func didShow(_ offer: MidgarOffer, at place: MidgarOfferPlace) {
        guard shownThisRun.insert("\(offer.id) \(place.rawValue)").inserted else {
            return
        }
        let now = surroundings.now()
        let today = surroundings.device().day(of: now)
        memory.note(offer.id, at: now) {
            $0.firstSeen = $0.firstSeen ?? now
            $0.showings += 1
            if place == .ribbon {
                $0.ribbonDays.append(today)
            }
        }
        if place == .ribbon {
            hadRibbon = true
            if self === Self.shared {
                Self.spoken.raise()
            }
        }
        remember()
        signal(.offerStep(campaign: offer.id, step: .seen), about: offer.campaign)
        signal(.offerView(campaign: offer.id, place: place), about: offer.campaign)
        decide()
    }

    /// The person opened it.
    public func didOpen(_ offer: MidgarOffer, at place: MidgarOfferPlace) {
        openedThisRun[offer.id] = place
        memory.note(offer.id, at: surroundings.now()) {
            $0.isRibbonOver = true
        }
        remember()
        signal(.offerStep(campaign: offer.id, step: .opened), about: offer.campaign)
        signal(.offerOpen(campaign: offer.id, place: place), about: offer.campaign)
        decide()
    }

    /// The person closed it without a look. The ribbon never comes back for this campaign.
    public func didClose(_ offer: MidgarOffer, at place: MidgarOfferPlace) {
        if place == .ribbon {
            memory.note(offer.id, at: surroundings.now()) { $0.isRibbonOver = true }
            remember()
        }
        signal(.offerClose(campaign: offer.id, place: place), about: offer.campaign)
        decide()
    }

    private func take(_ event: MidgarOffersShopEvent) {
        switch event {
        case .changed:
            break
        case .asked(let productID):
            if let campaign = seenCampaign(selling: productID) {
                signal(.offerStep(campaign: campaign.id, step: .pressed), about: campaign)
            }
        case .bought(let productID):
            if let campaign = seenCampaign(selling: productID) {
                signal(.offerStep(campaign: campaign.id, step: .bought), about: campaign)
                tellStory(of: campaign)
            }
            for id in memory.records.keys {
                memory.records[id]?.isSettled = true
            }
            remember()
        }
        Task { await self.evaluate() }
    }

    /// The campaign a product belongs to. One shelf carries one campaign; a gift may be in several, and then the one the person last had in front of them counts.
    private func seenCampaign(selling productID: String) -> MidgarCampaign? {
        (document?.campaigns ?? [])
            .filter { $0.deal.product == productID && memory.record($0.id)?.firstSeen != nil }
            .max { (memory.record($0.id)?.touched ?? .distantPast) < (memory.record($1.id)?.touched ?? .distantPast) }
    }

    private func tellStory(of campaign: MidgarCampaign) {
        guard let record = memory.record(campaign.id), let firstSeen = record.firstSeen else {
            return
        }
        let place = openedThisRun[campaign.id]
            ?? MidgarOfferPlace.allCases.last { shownThisRun.contains("\(campaign.id) \($0.rawValue)") }
            ?? .paywall
        signal(.offerStory(place: place, showingsBefore: .init(count: record.showings), since: .init(firstSeen: firstSeen, now: surroundings.now())), about: campaign)
    }

    // MARK: Deciding

    /// Asks the store who this is and what things cost, then decides. Calls that overlap share a run, and one that arrives in the middle makes it run once more.
    func evaluate() async {
        if let evaluation {
            isOutdated = true
            return await evaluation.value
        }
        let task = Task {
            repeat {
                isOutdated = false
                await ask()
                decide()
                report()
            } while isOutdated
        }
        evaluation = task
        await task.value
        evaluation = nil
    }

    private func ask() async {
        let campaigns = document?.campaigns ?? []
        guard !campaigns.isEmpty || document?.elsewhere.isEmpty == false else {
            return
        }
        person = await shop.offerPerson()
        let products = campaigns.reduce(into: Set<String>()) { $0.formUnion($1.deal.products) }
        quotes = products.isEmpty ? [:] : await shop.offerQuotes(for: products)
    }

    /// Decides from what is known already, and tells whoever listens when the answer changed.
    private func decide() {
        let next = person.map(resolve) ?? MidgarOffersResolution()
        let off = document?.off ?? []
        guard next != resolution || off != switchedOff else {
            return
        }
        let isNews = next.shown != resolution.shown || next.standing != resolution.standing || next.stock != resolution.stock || next.elsewhere != resolution.elsewhere || off != switchedOff
        resolution = next
        switchedOff = off
        if isNews {
            listeners.values.forEach { $0.yield() }
            NotificationCenter.default.post(name: Self.didChange, object: self)
        }
    }

    private func resolve(for person: MidgarOfferPerson) -> MidgarOffersResolution {
        let device = surroundings.device()
        let now = surroundings.now()
        let isNewInstall = device.installedAt.map { now.timeIntervalSince($0) < Self.newInstall } ?? true
        return MidgarOffersResolver(
            app: slug,
            person: person,
            device: device,
            quotes: quotes,
            memory: memory,
            isFirstRun: memory.runs <= 1 && isNewInstall,
            hadRibbon: hadRibbon,
            now: now
        ).resolve(document?.campaigns ?? [], elsewhere: document?.elsewhere ?? [])
    }

    // MARK: Counting

    /// Counts what became of every campaign that reached this install, once each. The reasons are for whoever does not get to see an offer, so an install that saw it gives none once it bought the thing or had its last ribbon.
    private func report() {
        for campaign in document?.campaigns ?? [] {
            guard let verdict = resolution.verdicts[campaign.id], verdict != .over else {
                continue
            }
            signal(.offerStep(campaign: campaign.id, step: .reached), about: campaign)
            switch verdict {
            case .fits:
                signal(.offerStep(campaign: campaign.id, step: .fits), about: campaign)
            case .held(.notSure) where !isSettled:
                continue
            case .held(.owned) where isLate(campaign):
                signal(.offerHeld(campaign: campaign.id, reason: .ownedLate), about: campaign)
            case .held(let reason) where !hasSeen(campaign):
                signal(.offerHeld(campaign: campaign.id, reason: reason), about: campaign)
            case .held, .over, .waiting:
                continue
            }
        }
    }

    private func hasSeen(_ campaign: MidgarCampaign) -> Bool {
        memory.record(campaign.id)?.firstSeen != nil
    }

    /// True when the person was shown a price for something they turn out to have had all along. It must never happen, so it is counted by a name of its own.
    private func isLate(_ campaign: MidgarCampaign) -> Bool {
        hasSeen(campaign) && memory.record(campaign.id)?.isSettled != true
    }

    /// Sends a signal once per run. A draft is his alone, so nothing about it is counted.
    private func signal(_ event: MidgarSignal, about campaign: MidgarCampaign) {
        guard !campaign.isDraft, told.insert("\(event)").inserted else {
            return
        }
        Task { [send = surroundings.signal] in await send(event) }
    }

    /// Forgets what was shown and said, but not who heard from the service when.
    func startOver() {
        memory.records = [:]
        memory.runs = max(memory.runs, 2)
        hadRibbon = false
        shownThisRun = []
        openedThisRun = [:]
        told = []
        remember()
    }

    private func remember() {
        memory.prune(live: Set((document?.campaigns ?? []).map(\.id)), at: surroundings.now())
        notebook.write(memory)
    }
}

// MARK: - Drafts

extension MidgarOffers {
    private var switches: UserDefaults {
        surroundings.suite.flatMap(UserDefaults.init) ?? .standard
    }

    var channel: MidgarOffersClient.Channel {
        isShowingDrafts ? .test : .people
    }

    /// Whether this install also reads the campaigns he has not published. Off until someone turns it on in the inspector, and always off outside a test install, so nothing unpublished meets a tester by accident.
    public var isShowingDrafts: Bool {
        isTestInstall && switches.bool(forKey: Self.draftsKey)
    }

    /// Turns drafts on or off for this test install and reads the offers again.
    public func showDrafts(_ isOn: Bool) async {
        switches.set(isOn, forKey: Self.draftsKey)
        document = await client.cached(channel)
        await refresh(force: true)
    }
}

extension MidgarSignal.OfferStoryShowingsBefore {
    init(count: Int) {
        self = count <= 1 ? .one : count == 2 ? .two : count == 3 ? .three : .more
    }
}

extension MidgarSignal.OfferStorySince {
    init(firstSeen: Date, now: Date) {
        let days = now.timeIntervalSince(firstSeen) / 86_400
        self = days < 1 ? .sameDay : days < 7 ? .week1 : days < 30 ? .month1 : .later
    }
}

/// A flag that goes up once and is read from anywhere.
private final class MidgarOffersFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var isUp = false

    var isRaised: Bool {
        lock.withLock { isUp }
    }

    func raise() {
        lock.withLock { isUp = true }
    }
}
