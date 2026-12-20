import Foundation
import MidgarCore

/// The developer's reply to a crash or freeze the person's device reported, shown as a banner at the top of the app: that the report arrived, that this version fixes it, or that an update does, with a button to the App Store page. Call ``install()`` once at launch, after `MidgarSignals.configure`; MidgarSignals decides when there is news and the banner never shows twice for the same news.
@MainActor
public enum MidgarCrashReplyBanner {
    /// Makes MidgarSignals show crash replies with this banner. It only hands over the presenter, so it can be called from any thread.
    public nonisolated static func install() {
        MidgarCrashReplyPresenter.current = { reply in
            await present(content(for: reply))
        }
    }

    /// What the banner says and offers for a reply.
    static func content(for reply: MidgarCrashReply) -> MidgarCrashReplyContent {
        let crash = reply.fault == .crash
        switch reply.news {
        case .received:
            return MidgarCrashReplyContent(
                title: crash ? MidgarUIStrings.crashReportReceived : MidgarUIStrings.freezeReportReceived,
                message: crash ? MidgarUIStrings.sorryCrashed : MidgarUIStrings.sorryFroze,
                systemImage: "envelope.open.fill",
                isGoodNews: false,
                action: nil,
                lifetime: 9
            )
        case .fixedHere:
            return MidgarCrashReplyContent(
                title: MidgarUIStrings.fixedInThisVersion,
                message: crash ? MidgarUIStrings.crashFixedThanks : MidgarUIStrings.freezeFixedThanks,
                systemImage: "checkmark.seal.fill",
                isGoodNews: true,
                action: nil,
                lifetime: 9
            )
        case .fixedInUpdate(let version, let storeURL):
            return MidgarCrashReplyContent(
                title: MidgarUIStrings.fixedInVersion(version),
                message: crash ? MidgarUIStrings.crashFixedUpdate : MidgarUIStrings.freezeFixedUpdate,
                systemImage: "arrow.down.app.fill",
                isGoodNews: true,
                action: storeURL,
                lifetime: 15
            )
        }
    }

    /// How long the banner waits after the app comes to the front, so it does not land in the middle of the launch.
    static let settleDelay: Duration = .milliseconds(1_200)
    /// How long it waits for the app to come to the front at all before it gives up until the next time.
    static let activationWait: Duration = .seconds(60)
}

/// The words, the symbol and the action of one crash reply banner, whether it says the fault is fixed (its symbol then takes the theme's success colour), and how many seconds it stays.
struct MidgarCrashReplyContent: Equatable {
    let title: String
    let message: String
    let systemImage: String
    let isGoodNews: Bool
    let action: URL?
    let lifetime: TimeInterval
}
