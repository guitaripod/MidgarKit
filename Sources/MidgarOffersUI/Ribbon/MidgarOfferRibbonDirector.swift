import Foundation
import MidgarOffers
import MidgarUI

/// Decides when the ribbon comes out on one screen and when it goes. It knows no views: the screen tells it when it appears and leaves, and it asks whether the moment is good.
///
/// The ribbon waits until the screen has settled and nothing lies over it. It comes out once per run of the app, stays for ``lifetime`` unless someone is busy with it, and goes at once, without a word, when the campaign is stopped or the person turns out to have the thing.
@MainActor
final class MidgarOfferRibbonDirector {
    /// How long the ribbon stays when nobody touches it.
    static let lifetime: TimeInterval = 14
    /// How long the screen rests before the ribbon lands on it.
    static let settling: Duration = .milliseconds(1_400)
    /// How often it looks again while the moment is not good.
    static let patience: Duration = .seconds(2)

    /// What the director needs from the screen.
    struct Stage {
        /// Whether the screen is in front, at rest, and nothing covers it.
        var isClear: @MainActor () -> Bool
        /// Gets the ribbon ready while the screen rests, so that landing it costs no frame.
        var prepare: @MainActor (MidgarOffer) async -> Void = { _ in }
        /// Puts the ribbon out. The ribbon says how it ended.
        var present: @MainActor (MidgarOffer, @escaping @MainActor (MidgarBanner.End) -> Void) -> Void
        /// Takes the ribbon back.
        var withdraw: @MainActor () -> Void
        /// Opens the app's plans.
        var openPlans: @MainActor (MidgarOffer) -> Void
    }

    private let stage: Stage
    private let offers: @MainActor () -> MidgarOffers?
    private let sleep: @Sendable (Duration) async throws -> Void
    private var watch: Task<Void, Never>?
    private(set) var showing: MidgarOffer?

    init(
        stage: Stage,
        offers: @escaping @MainActor () -> MidgarOffers? = { .shared },
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.stage = stage
        self.offers = offers
        self.sleep = sleep
    }

    /// The screen is in front.
    func appeared() {
        guard watch == nil else {
            return
        }
        watch = Task { [weak self] in await self?.follow() }
    }

    /// The screen has left, and the ribbon with it.
    func left() {
        watch?.cancel()
        watch = nil
        if showing != nil {
            stage.withdraw()
        }
    }

    private func follow() async {
        guard let offers = await configured() else {
            return
        }
        let changes = offers.changes()
        await comeOut(offers)
        for await _ in changes {
            guard !Task.isCancelled else {
                return
            }
            if let showing {
                if !offers.stands(showing) {
                    stage.withdraw()
                }
            } else {
                await comeOut(offers)
            }
        }
    }

    /// The app's offers, once the app has made them: a screen can be there first.
    private func configured() async -> MidgarOffers? {
        while true {
            if let offers = offers() {
                return offers
            }
            guard await rest(Self.patience) else {
                return nil
            }
        }
    }

    /// Puts the ribbon out once the moment is good, for as long as there is an offer for it.
    private func comeOut(_ offers: MidgarOffers) async {
        guard showing == nil, offers.offer(at: .ribbon) != nil, await rest(Self.settling) else {
            return
        }
        var ready: MidgarOffer?
        while let next = offers.offer(at: .ribbon), ready != next || !stage.isClear() {
            if stage.isClear() {
                await stage.prepare(next)
                ready = next
                guard !Task.isCancelled else {
                    return
                }
            } else if await !rest(Self.patience) {
                return
            }
        }
        guard let offer = offers.offer(at: .ribbon) else {
            return
        }
        showing = offer
        stage.present(offer) { [weak self] end in self?.ended(offer, end) }
        offers.didShow(offer, at: .ribbon)
    }

    /// Waits, and answers whether the screen is still there.
    private func rest(_ time: Duration) async -> Bool {
        try? await sleep(time)
        return !Task.isCancelled
    }

    private func ended(_ offer: MidgarOffer, _ end: MidgarBanner.End) {
        showing = nil
        switch end {
        case .acted:
            offers()?.didOpen(offer, at: .ribbon)
            if !MidgarOfferDoor.opens(offer) {
                stage.openPlans(offer)
            }
        case .closed:
            offers()?.didClose(offer, at: .ribbon)
        case .faded, .withdrawn:
            break
        }
    }
}
