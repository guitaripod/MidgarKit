import Foundation
import MidgarCore

/// Passes: an owner lends the app to a friend for a month, and gets another app for good when the friend keeps it.
///
/// ``MidgarOffers/configure(slug:shop:alsoOwns:)`` makes ``shared``, so an app has nothing to set up. It hands the links that open it to ``receive(_:)`` and shows the Kit's own screens (`MidgarPassDoor` in `MidgarPortal`). While Marcus has passes switched off for the app, there is nothing to show and nothing is asked.
@MainActor
public final class MidgarPasses {
    public internal(set) static var shared: MidgarPasses?

    /// Posted on the main thread each time ``standing`` or ``invitation`` has changed.
    public nonisolated static let didChange = Notification.Name("MidgarPassesDidChange")

    /// How long after a purchase the ledger may take to know of it: the waits between the looks.
    private static let looksAfterPurchase: [Duration] = [.zero, .seconds(2), .seconds(5), .seconds(12)]

    public let slug: String
    /// What this person has to pass on. Empty until it is known, and while passes are off.
    public private(set) var standing = MidgarPassStanding()
    /// A pass somebody sent this person and they have not answered.
    public private(set) var invitation: MidgarPassInvitation?

    private let service: any MidgarPassesService
    private let shop: any MidgarOffersShop
    private let refreshShop: @Sendable () async -> Void
    private let terms: @MainActor () -> MidgarPassTerms?
    private let surroundings: MidgarOffers.Surroundings
    private let notebook: MidgarPassesNotebook
    private var memory: MidgarPassesMemory
    private var askedAt: Date?
    private var asking: Task<Void, Never>?
    private var listening: Task<Void, Never>?

    /// - Parameters:
    ///   - refreshShop: Asks the app's store what the person owns again.
    ///   - terms: What the app's document says of passes right now.
    init(
        slug: String, service: any MidgarPassesService, shop: any MidgarOffersShop, refreshShop: @escaping @Sendable () async -> Void,
        terms: @escaping @MainActor () -> MidgarPassTerms?, surroundings: MidgarOffers.Surroundings
    ) {
        self.slug = slug
        self.service = service
        self.shop = shop
        self.refreshShop = refreshShop
        self.terms = terms
        self.surroundings = surroundings
        notebook = MidgarPassesNotebook(directory: surroundings.directory, slug: slug)
        memory = notebook.read()
        invitation = memory.invitation
    }

    /// Whether the app is passed on at all right now.
    public var isOn: Bool {
        terms() != nil
    }

    /// The apps a giver may pick from, by registry slug.
    public var rewards: [String] {
        terms()?.rewards ?? []
    }

    /// How the giver signs a pass, as they wrote it last.
    public var signature: String? {
        memory.signature
    }

    // MARK: Staying up to date

    func start() {
        guard listening == nil else {
            return
        }
        listening = Task { [weak self, shop] in
            for await event in await shop.offerEvents() {
                guard case .bought = event else { continue }
                await self?.noteAPurchase()
            }
        }
    }

    func stop() {
        listening?.cancel()
        listening = nil
        asking?.cancel()
    }

    /// Asks the service what became of the passes, at most every 15 minutes unless forced. Only of someone it concerns: an owner, or a person who holds or has lent a pass.
    public func refresh(force: Bool = false) async {
        if let asking {
            await asking.value
            guard force else { return }
        }
        let task = Task { await look(force: force) }
        asking = task
        await task.value
        asking = nil
    }

    private func look(force: Bool) async {
        guard isOn || memory.isInvolved else {
            return show(MidgarPassStanding())
        }
        if askedAt == nil, let kept = memory.standing {
            show(kept)
        }
        if !force, let askedAt, surroundings.now().timeIntervalSince(askedAt) < MidgarOffersClient.shortestPause {
            return
        }
        guard await concernsThem() else {
            return show(MidgarPassStanding())
        }
        do {
            let answer = try await service.standing()
            askedAt = surroundings.now()
            take(answer)
        } catch {
            surroundings.logger("passes \(slug): \(error)")
        }
    }

    private func concernsThem() async -> Bool {
        guard !memory.isInvolved else {
            return true
        }
        return await !shop.offerPerson().owns.isEmpty
    }

    private func take(_ answer: MidgarPassStanding) {
        let dressed = memory.dress(answer)
        if let until = memory.borrowedUntil, answer.borrowedUntil == nil, until <= surroundings.now(), !answer.owns {
            signal(.used)
        }
        memory.borrowedUntil = answer.borrowedUntil ?? memory.borrowedUntil
        memory.standing = dressed
        notebook.write(memory)
        if !dressed.ready.isEmpty {
            signal(.ready)
        }
        show(dressed)
    }

    private func show(_ next: MidgarPassStanding) {
        guard next != standing else {
            return
        }
        standing = next
        announce()
    }

    private func announce() {
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    /// Something was bought here. The ledger hears of it a moment later, and then the buyer has passes too.
    private func noteAPurchase() async {
        if memory.borrowedUntil != nil {
            signal(.bought)
        }
        for wait in Self.looksAfterPurchase {
            try? await surroundings.sleep(wait)
            await refresh(force: true)
            if standing.owns || !isOn { return }
        }
    }

    // MARK: Giving

    /// The owner has their passes in front of them.
    public func didShow() {
        signal(.held)
    }

    /// Makes a pass and returns it with its link, signed with the giver's name when they gave one.
    ///
    /// - Parameters:
    ///   - label: Who it is for. It stays on this phone.
    ///   - signature: The name the friend reads. It travels in the part of the link no server sees.
    public func lend(for label: String?, signedBy signature: String?) async throws(MidgarPassProblem) -> MidgarPass {
        var (pass, isAgain) = try await service.lend()
        memory.signature = signature.flatMap(MidgarPassLink.name)
        memory.labels[pass.id] = label.flatMap(MidgarPassLink.name)
        memory.links[pass.id] = pass.link.map { MidgarPassLink.signed($0, by: memory.signature) }
        pass.label = memory.labels[pass.id]
        pass.link = memory.links[pass.id]
        var next = standing
        next.left = max(0, next.left - 1)
        next.passes.insert(pass, at: 0)
        keep(next)
        signal(.sent)
        if isAgain {
            signal(.again)
        }
        return pass
    }

    /// Writes who a pass is for, on this phone only.
    public func label(_ id: String, as text: String?) {
        memory.labels[id] = text.flatMap(MidgarPassLink.name)
        keep(memory.dress(standing))
    }

    /// Takes back a pass nobody has opened, so it can go to someone else.
    public func takeBack(_ id: String) async throws(MidgarPassProblem) {
        do throws(MidgarPassProblem) {
            try await service.takeBack(id)
        } catch {
            await refresh(force: true)
            throw error
        }
        var next = standing
        guard let index = next.passes.firstIndex(where: { $0.id == id }) else {
            return
        }
        next.passes[index].state = .returned
        next.left = min(next.count, next.left + 1)
        keep(memory.dress(next))
    }

    /// What may be picked for a pass, without the apps the owner has already.
    public func choice(for pass: MidgarPass) async -> [String] {
        let owned = await shop.offerPerson().ownedApps ?? []
        return pass.choice.filter { !owned.contains($0) }
    }

    /// Gives the owner an app for a friend who kept this one. It is theirs for good, on every device they sign in on.
    public func pick(_ app: String, for id: String) async throws(MidgarPassProblem) {
        let picked = try await service.pick(app, for: id)
        var next = standing
        if let index = next.passes.firstIndex(where: { $0.id == id }) {
            next.passes[index] = picked
        }
        keep(memory.dress(next))
        signal(.picked)
        await refreshShop()
    }

    private func keep(_ next: MidgarPassStanding) {
        memory.standing = next
        notebook.write(memory)
        show(next)
    }

    // MARK: Being lent the app

    /// Takes a link that opened the app. True when it is a pass of this app, which then waits as ``invitation`` until the person answers, however often the app is closed before.
    @discardableResult
    public func receive(_ url: URL) -> Bool {
        guard let link = MidgarPassLink(url, slug: slug) else {
            return false
        }
        guard invitation?.token != link.token else {
            return true
        }
        invite(MidgarPassInvitation(token: link.token, giver: link.giver))
        return true
    }

    /// Asks how long the pass is for and whether it is still good, before the friend is asked anything. A pass that is not is put away.
    public func readInvitation() async throws(MidgarPassProblem) {
        guard var asked = invitation else {
            throw .gone
        }
        do throws(MidgarPassProblem) {
            asked.days = try await service.days(of: asked.token)
        } catch {
            if error.isFinal { decline() }
            throw error
        }
        guard invitation?.token == asked.token else {
            return
        }
        invite(asked)
    }

    /// Starts the friend's month. The app is open when this returns.
    public func accept() async throws(MidgarPassProblem) {
        guard let invitation else {
            throw .gone
        }
        do throws(MidgarPassProblem) {
            memory.borrowedUntil = try await service.claim(invitation.token)
        } catch {
            if error.isFinal { decline() }
            throw error
        }
        signal(.claimed)
        await refreshShop()
        invite(nil)
        await refresh(force: true)
    }

    /// Puts the invitation away. The pass stays good: the same link brings it back.
    public func decline() {
        invite(nil)
    }

    private func invite(_ next: MidgarPassInvitation?) {
        guard next != invitation else {
            return
        }
        invitation = next
        memory.invitation = next
        notebook.write(memory)
        announce()
    }

    private func signal(_ step: MidgarSignal.PassStepStep) {
        Task { [send = surroundings.signal] in await send(.passStep(step: step)) }
    }
}
