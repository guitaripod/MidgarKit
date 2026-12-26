#if os(iOS)
import MidgarOffers
import MidgarStage
import MidgarUI
import UIKit

/// What a friend sees when they open a pass: whose ring it is with room for one more, what they get, what the giver gets, and one button.
@available(iOS 17.0, *)
@MainActor
final class PassInvitationViewController: PassPageController, PassLetter {
    private let passes: MidgarPasses
    private let invitation: MidgarPassInvitation

    var token: String { invitation.token }

    init(_ passes: MidgarPasses, invitation: MidgarPassInvitation) {
        self.passes = passes
        self.invitation = invitation
        super.init(ring: MidgarRingLook(own: PassHost.color, hasRoom: true), label: "Invitation ring")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        isModalInPresentation = true
        greet(days: invitation.days)
        hero.primary.offer(PassStrings.start) { [weak self] in self?.start() }
        hero.secondary.offer(PassStrings.notNow) { [weak self] in
            self?.passes.decline()
            self?.dismiss(animated: true)
        }
        Task {
            do throws(MidgarPassProblem) {
                try await passes.readInvitation()
                change { greet(days: passes.invitation?.days) }
            } catch {
                explain(error)
            }
        }
    }

    private func greet(days: Int?) {
        let app = PassHost.name
        let headline = invitation.giver.map { PassStrings.isLending($0, app) } ?? PassStrings.someoneIsLending(app)
        let gets = invitation.giver.map(PassStrings.gets) ?? PassStrings.friendGets
        hero.say(headline, [days.map { PassStrings.everythingIsOpen(for: PassPage.days($0)) }, gets].compactMap { $0 }.joined(separator: "\n\n"))
    }

    private func start() {
        guard !hero.primary.isWorking else { return }
        hero.primary.isWorking = true
        change { hero.complain(nil) }
        Task {
            do throws(MidgarPassProblem) {
                try await passes.accept()
                welcome()
            } catch {
                explain(error)
            }
            hero.primary.isWorking = false
        }
    }

    /// The friend's strand joins the ring, and the page says how long the app is theirs.
    private func welcome() {
        MidgarHaptics.shared.play(.success)
        hero.ring.look = MidgarRingLook(own: PassHost.color, friends: [MidgarRingLook.friendColors[0]])
        hero.ring.pulse()
        change {
            let until = passes.standing.borrowedUntil.map { PassPage.day($0) }
            hero.say(until.map(PassStrings.isYours) ?? PassHost.name, "")
            hero.secondary.isHidden = true
            hero.primary.offer(PassStrings.done) { [weak self] in self?.dismiss(animated: true) }
        }
        UIAccessibility.post(notification: .screenChanged, argument: hero)
    }

    /// A pass that is no good any more leaves nothing to press but the way out.
    private func explain(_ problem: MidgarPassProblem) {
        change {
            hero.complain(PassStrings.problem(problem, app: PassHost.name))
            guard passes.invitation == nil else { return }
            hero.secondary.isHidden = true
            hero.primary.offer(PassStrings.done) { [weak self] in self?.dismiss(animated: true) }
        }
    }
}
#endif
