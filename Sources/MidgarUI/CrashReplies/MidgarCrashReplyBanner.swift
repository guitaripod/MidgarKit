import Foundation
import MidgarCore
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// The developer's reply to a crash or freeze the person's device reported, shown as a banner at the top of the app: that the report arrived, that this version fixes it, or that an update does, with a button to the App Store page. Call ``install()`` once at launch, after `MidgarSignals.configure`; MidgarSignals decides when there is news and the banner never shows twice for the same news.
@MainActor
public enum MidgarCrashReplyBanner {
    /// Lets the person tell what they were doing, for a report that just arrived. The bug board sets it; without it the banner only says that the report is here.
    package static var tellMore: (@MainActor (MidgarCrashReply) -> Void)?

    /// Makes MidgarSignals show crash replies with this banner. It only hands over the presenter, so it can be called from any thread.
    public nonisolated static func install() {
        MidgarCrashReplyPresenter.current = { reply in
            await MidgarBannerPresenter.present(banner(for: reply))
        }
    }

    /// What the banner says and offers for a reply. tvOS has no button in it, since the banner there takes no focus.
    static func banner(for reply: MidgarCrashReply) -> MidgarBanner {
        let crash = reply.fault == .crash
        switch reply.news {
        case .received:
            return MidgarBanner(
                mark: .symbol("envelope.open.fill"),
                title: crash ? MidgarUIStrings.crashReportReceived : MidgarUIStrings.freezeReportReceived,
                message: crash ? MidgarUIStrings.sorryCrashed : MidgarUIStrings.sorryFroze,
                action: tellMore.map { tell in MidgarBanner.Action(title: MidgarUIStrings.tellWhatHappened) { tell(reply) } },
                lifetime: tellMore == nil ? 9 : 15
            )
        case .fixedHere:
            return MidgarBanner(
                mark: .symbol("checkmark.seal.fill", isGoodNews: true),
                title: MidgarUIStrings.fixedInThisVersion,
                message: crash ? MidgarUIStrings.crashFixedThanks : MidgarUIStrings.freezeFixedThanks,
                lifetime: 9
            )
        case .fixedInUpdate(let version, let storeURL):
            return MidgarBanner(
                mark: .symbol("arrow.down.app.fill", isGoodNews: true),
                title: MidgarUIStrings.fixedInVersion(version),
                message: crash ? MidgarUIStrings.crashFixedUpdate : MidgarUIStrings.freezeFixedUpdate,
                action: MidgarBanner.Action(title: MidgarUIStrings.update) { open(storeURL) },
                lifetime: 15
            )
        }
    }

    private static func open(_ url: URL) {
        #if canImport(UIKit)
        UIApplication.shared.open(url)
        #elseif canImport(AppKit)
        NSWorkspace.shared.open(url)
        #endif
    }
}
