#if os(iOS)
import MidgarOffers
import UIKit

/// A pass that goes along with something the person is sending anyway, such as a picture of their year.
@available(iOS 17.0, *)
@MainActor
public struct MidgarPassCompanion {
    /// What the share sheet takes beside the picture: the link, with the app's icon and what it is.
    public let item: any UIActivityItemSource
    private let id: String

    /// The words of the switch that sends one along, or nil while the person has none to give. The switch starts off every time and nothing else asks for it.
    public static var words: (title: String, detail: String)? {
        guard let passes = MidgarPasses.shared, passes.isOn, passes.standing.owns, passes.standing.left > 0 else {
            return nil
        }
        return (PassStrings.include, PassStrings.firstToOpen(PassHost.name, for: PassPage.days(passes.standing.days)))
    }

    /// Makes the pass, signed as the person signed the last one.
    public static func make() async throws -> MidgarPassCompanion {
        guard let passes = MidgarPasses.shared else {
            throw Refusal(words: PassStrings.problem(.offline, app: PassHost.name))
        }
        do {
            let pass = try await passes.lend(for: nil, signedBy: passes.signature)
            guard let link = pass.link else {
                throw MidgarPassProblem.offline
            }
            return MidgarPassCompanion(item: PassShareItem(link, title: PassStrings.lent(PassHost.name, for: PassPage.days(passes.standing.days))), id: pass.id)
        } catch let problem as MidgarPassProblem {
            throw Refusal(words: PassStrings.problem(problem, app: PassHost.name))
        }
    }

    /// Takes the pass back because the picture was not sent, so closing the share sheet costs the person nothing.
    public func takeBack() async {
        try? await MidgarPasses.shared?.takeBack(id)
    }

    /// Why there is no pass, in words for the person.
    private struct Refusal: LocalizedError {
        let words: String
        var errorDescription: String? { words }
    }
}
#endif
