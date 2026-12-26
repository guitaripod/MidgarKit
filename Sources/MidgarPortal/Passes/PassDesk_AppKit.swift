#if canImport(AppKit) && !canImport(UIKit)
import AppKit
import Combine
import MidgarOffers
import MidgarStage

/// What the Mac's pass pages show and do: the owner's passes, the form that sends one, the apps to pick from, and the pass somebody sent.
@available(macOS 14.0, *)
@MainActor
final class PassDesk: ObservableObject {
    enum Page: Equatable {
        case owner
        case send
        case pick(MidgarPass)
        case picked(MidgarApp)
        case invitation(MidgarPassInvitation)
        case welcome(Date?)
    }

    @Published private(set) var page: Page
    @Published private(set) var standing: MidgarPassStanding
    @Published private(set) var apps: [MidgarApp] = []
    @Published private(set) var problem: String?
    @Published private(set) var isWorking = false
    /// How many laps of light the ring was asked for.
    @Published private(set) var laps = 0
    @Published var chosen: MidgarApp?
    @Published var friend = ""
    @Published var giver: String

    var onShare: ((URL) -> Void)?
    var onClose: (() -> Void)?

    let passes: MidgarPasses
    let isAfterPurchase: Bool
    private let facts = PassAppFacts.known
    private var news: AnyCancellable?

    init(_ passes: MidgarPasses, page: Page, isAfterPurchase: Bool = false) {
        self.passes = passes
        self.page = page
        self.isAfterPurchase = isAfterPurchase
        standing = passes.standing
        giver = passes.signature ?? ""
        news = NotificationCenter.default.publisher(for: MidgarPasses.didChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.follow() } }
    }

    /// Asks for what is new once the page is on screen.
    func open() {
        switch page {
        case .invitation: read()
        default:
            passes.didShow()
            Task { await passes.refresh(force: true) }
        }
        if case .pick(let pass) = page { list(for: pass) }
    }

    private func follow() {
        standing = passes.standing
    }

    // MARK: What it says

    var owner: PassPage {
        PassPage(standing, app: PassHost.name, own: PassHost.color, isAfterPurchase: isAfterPurchase, facts: facts)
    }

    var ring: MidgarRingLook {
        switch page {
        case .owner, .send:
            return PassPage.ring(standing, own: PassHost.color, facts)
        case .pick:
            return ring(with: chosen)
        case .picked(let app):
            return ring(with: app)
        case .invitation:
            return MidgarRingLook(own: PassHost.color, hasRoom: true)
        case .welcome:
            return MidgarRingLook(own: PassHost.color, friends: [MidgarRingLook.friendColors[0]])
        }
    }

    /// The ring with the friend's strand in the colour of the app that is chosen.
    private func ring(with app: MidgarApp?) -> MidgarRingLook {
        var look = PassPage.ring(standing, own: PassHost.color, facts)
        if let color = app?.slug.flatMap(facts.color), !look.friends.isEmpty { look.friends[look.friends.count - 1] = color }
        return look
    }

    // MARK: What it does

    func goBack() {
        problem = nil
        chosen = nil
        page = .owner
    }

    func startSending() {
        problem = nil
        friend = ""
        page = .send
    }

    func startPicking(_ id: String) {
        guard let pass = standing.passes.first(where: { $0.id == id }) else { return }
        problem = nil
        page = .pick(pass)
        list(for: pass)
    }

    private func list(for pass: MidgarPass) {
        Task {
            let choice = await passes.choice(for: pass)
            apps = choice.compactMap { facts.apps[$0] }.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
        }
    }

    func send() {
        work { [self] () async throws(MidgarPassProblem) in
            guard let link = try await passes.lend(for: friend, signedBy: giver).link else { throw .trouble }
            page = .owner
            onShare?(link)
        }
    }

    func takeBack(_ id: String) {
        work { [self] () async throws(MidgarPassProblem) in try await passes.takeBack(id) }
    }

    func take(_ app: MidgarApp) {
        guard case .pick(let pass) = page, let slug = app.slug else { return }
        work { [self] () async throws(MidgarPassProblem) in
            try await passes.pick(slug, for: pass.id)
            page = .picked(app)
            laps += 1
        }
    }

    func accept() {
        work { [self] () async throws(MidgarPassProblem) in
            try await passes.accept()
            page = .welcome(passes.standing.borrowedUntil)
            laps += 1
        }
    }

    func decline() {
        passes.decline()
        onClose?()
    }

    /// The link went to a friend, which sends a light round the ring.
    func didShare() {
        laps += 1
    }

    /// Learns how long the pass is for and whether it is still good.
    private func read() {
        Task {
            do throws(MidgarPassProblem) {
                try await passes.readInvitation()
                if let known = passes.invitation { page = .invitation(known) }
            } catch {
                problem = PassStrings.problem(error, app: PassHost.name)
            }
        }
    }

    private func work(_ job: @escaping @MainActor () async throws(MidgarPassProblem) -> Void) {
        guard !isWorking else { return }
        isWorking = true
        problem = nil
        Task {
            do throws(MidgarPassProblem) {
                try await job()
            } catch {
                problem = PassStrings.problem(error, app: PassHost.name)
            }
            isWorking = false
        }
    }
}
#endif
