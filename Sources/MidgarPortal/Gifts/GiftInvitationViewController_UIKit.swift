#if os(iOS)
import MidgarOffers
import MidgarStage
import MidgarUI
import StoreKit
import UIKit

/// What a friend sees when they open a gift: who gave it, that it is for good, and one button.
@available(iOS 17.0, *)
@MainActor
final class GiftInvitationViewController: PassPageController, PassLetter {
    private let gifts: MidgarGifts
    private let invitation: MidgarGiftInvitation
    private var isSubscribed = false

    var token: String { invitation.token }

    init(_ gifts: MidgarGifts, invitation: MidgarGiftInvitation) {
        self.gifts = gifts
        self.invitation = invitation
        super.init(ring: MidgarRingLook(own: PassHost.color, hasRoom: true), label: "Gift ring")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        isModalInPresentation = true
        greet()
        hero.primary.offer(GiftStrings.open) { [weak self] in self?.open() }
        hero.secondary.offer(PassStrings.notNow) { [weak self] in
            self?.gifts.decline()
            self?.dismiss(animated: true)
        }
        Task {
            do throws(MidgarGiftProblem) {
                try await gifts.readInvitation()
                isSubscribed = gifts.invitation?.isSubscribed ?? false
                change { greet() }
            } catch {
                explain(error)
            }
        }
    }

    private func greet() {
        let app = PassHost.name
        let headline = invitation.giver.map { GiftStrings.gave($0, app) } ?? GiftStrings.someoneGave(app)
        hero.say(headline, [GiftStrings.everythingIsYours, isSubscribed ? GiftStrings.stillPays : nil].compactMap { $0 }.joined(separator: "\n\n"))
    }

    private func open() {
        guard !hero.primary.isWorking else { return }
        hero.primary.isWorking = true
        change { hero.complain(nil) }
        Task {
            do throws(MidgarGiftProblem) {
                isSubscribed = try await gifts.accept()
                welcome()
            } catch {
                explain(error)
            }
            hero.primary.isWorking = false
        }
    }

    /// The friend's strand joins the ring, and someone who pays by the month is led to where that ends.
    private func welcome() {
        MidgarHaptics.shared.play(.success)
        hero.ring.look = MidgarRingLook(own: PassHost.color, friends: [MidgarRingLook.friendColors[0]])
        hero.ring.pulse()
        change {
            hero.say(PassStrings.nowYours(PassHost.name), [GiftStrings.isOpen, isSubscribed ? GiftStrings.cancelNow : nil].compactMap { $0 }.joined(separator: "\n\n"))
            hero.primary.offer(PassStrings.done) { [weak self] in self?.dismiss(animated: true) }
            hero.secondary.isHidden = true
            if isSubscribed { hero.secondary.offer(GiftStrings.subscriptions) { [weak self] in self?.manageSubscription() } }
        }
        UIAccessibility.post(notification: .screenChanged, argument: hero)
    }

    private func manageSubscription() {
        guard let scene = view.window?.windowScene else { return }
        Task { try? await AppStore.showManageSubscriptions(in: scene) }
    }

    /// A gift that is no good to them leaves nothing to press but the way out.
    private func explain(_ problem: MidgarGiftProblem) {
        change {
            hero.complain(GiftStrings.problem(problem, app: PassHost.name))
            guard gifts.invitation == nil else { return }
            hero.secondary.isHidden = true
            hero.primary.offer(PassStrings.done) { [weak self] in self?.dismiss(animated: true) }
        }
    }
}
#endif
