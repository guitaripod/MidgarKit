#if canImport(AppKit) && !canImport(UIKit)
import AppKit
import Combine
import MidgarOffers
import MidgarStage

/// What the Mac's gift pages show and do: what a gift is and costs, the form that buys one, and the gift somebody sent.
@available(macOS 14.0, *)
@MainActor
final class GiftDesk: ObservableObject {
    enum Page: Equatable {
        case giver
        case form
        case invitation(MidgarGiftInvitation)
        case welcome(isSubscribed: Bool)
    }

    @Published private(set) var page: Page
    @Published private(set) var standing: MidgarGiftStanding
    @Published private(set) var problem: String?
    @Published private(set) var isWorking = false
    /// How many laps of light the ring was asked for.
    @Published private(set) var laps = 0
    @Published var friend = ""
    @Published var giver: String

    var onShare: ((URL) -> Void)?
    var onClose: (() -> Void)?

    let gifts: MidgarGifts
    let offer: MidgarOffer?
    private var news: AnyCancellable?

    /// - Parameter offer: The gift that is sold now, or nil to look after the ones that were given.
    init(_ gifts: MidgarGifts, page: Page, offer: MidgarOffer? = nil) {
        self.gifts = gifts
        self.page = page
        self.offer = offer
        standing = gifts.standing
        giver = gifts.signature ?? ""
        news = NotificationCenter.default.publisher(for: MidgarGifts.didChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.follow() } }
    }

    /// Asks for what is new once the page is on screen.
    func open() {
        if case .invitation = page { return read() }
        Task { await gifts.refresh(force: true) }
    }

    /// A link that came late says itself that the wait is over.
    private func follow() {
        guard standing != gifts.standing else { return }
        standing = gifts.standing
        problem = nil
    }

    var content: GiftPage {
        GiftPage(standing, offer: offer, own: PassHost.color)
    }

    var ring: MidgarRingLook {
        switch page {
        case .giver, .form: content.ring
        case .invitation: MidgarRingLook(own: PassHost.color, hasRoom: true)
        case .welcome: MidgarRingLook(own: PassHost.color, friends: [MidgarRingLook.friendColors[0]])
        }
    }

    /// Whether a gift waits for a yes or a no, which the page's own buttons give.
    var isAnswering: Bool {
        guard case .invitation = page else { return false }
        return gifts.invitation != nil
    }

    // MARK: What it does

    func goBack() {
        problem = nil
        page = .giver
    }

    func start() {
        problem = nil
        friend = ""
        page = .form
    }

    /// Takes the payment and shares the link. What is paid for already closes the form, so nobody pays twice.
    func give() {
        guard let product = offer?.deal.product else { return }
        work { [self] () async throws(MidgarGiftProblem) in
            do throws(MidgarGiftProblem) {
                guard let link = try await gifts.give(product, for: friend, signedBy: giver).link else { throw .isOnItsWay }
                page = .giver
                onShare?(link)
            } catch {
                if [.waitsForApproval, .isOnItsWay].contains(error) { page = .giver }
                throw error
            }
        }
    }

    func accept() {
        work { [self] () async throws(MidgarGiftProblem) in
            page = .welcome(isSubscribed: try await gifts.accept())
            laps += 1
        }
    }

    func decline() {
        gifts.decline()
        onClose?()
    }

    /// The link went to a friend, which sends a light round the ring.
    func didShare() {
        laps += 1
    }

    /// Learns whether the gift is still good, and whether they pay for the app now.
    private func read() {
        Task {
            do throws(MidgarGiftProblem) {
                try await gifts.readInvitation()
                if let known = gifts.invitation { page = .invitation(known) }
            } catch {
                problem = GiftStrings.problem(error, app: PassHost.name)
            }
        }
    }

    private func work(_ job: @escaping @MainActor () async throws(MidgarGiftProblem) -> Void) {
        guard !isWorking else { return }
        isWorking = true
        problem = nil
        Task {
            do throws(MidgarGiftProblem) {
                try await job()
            } catch {
                problem = error == .cancelled ? nil : GiftStrings.problem(error, app: PassHost.name)
            }
            isWorking = false
        }
    }
}
#endif
