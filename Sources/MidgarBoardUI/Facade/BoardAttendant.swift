import Foundation
import MidgarBoard
import MidgarCore
import MidgarUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Looks after the board while the app runs: tells it when the app comes to the front and leaves it, and tells the person what is new in a banner.
@MainActor
final class BoardAttendant {
    static let shared = BoardAttendant()

    /// How long a banner about an answer stays.
    static let newsLifetime: TimeInterval = 12

    private var model: MidgarBoardModel?
    private var isTelling = false
    #if os(iOS)
    private var screenshots: BoardScreenshotWatch?
    #endif

    /// Begins to look after a board. An app may install it before the system has made its application object, so whatever asks that object waits for the first turn of the run loop.
    func attend(to model: MidgarBoardModel) {
        self.model = model
        watch(Self.cameToFront) { [weak self] in self?.wake() }
        watch(Self.leftFront) { [weak self] in self?.rest() }
        if model.configuration.audience == .everyone {
            MidgarCrashReplyBanner.tellMore = { MidgarBugBoard.tell(about: $0) }
            #if os(iOS)
            screenshots = BoardScreenshotWatch(model: model)
            #elseif os(macOS)
            watch(Self.cameToFront) { MidgarBugBoard.offerMenuItem() }
            #endif
        }
        Task {
            takeUp()
        }
    }

    /// Does what the board does whenever the app comes to the front, in case it is there already.
    private func takeUp() {
        if Self.isInFront {
            wake()
        }
        guard model?.configuration.audience == .everyone else {
            return
        }
        #if os(iOS)
        MidgarBugBoard.offerQuickAction()
        #elseif os(macOS)
        MidgarBugBoard.offerMenuItem()
        #endif
    }

    /// Shows the newest answer the person has not been told about, a moment after it came. An answer that finds the board open or another banner in its place waits for the next occasion.
    func tellNews() {
        guard let model, !isTelling, maySpeak, model.news != nil else {
            return
        }
        isTelling = true
        Task {
            try? await Task.sleep(for: MidgarBannerPresenter.settleDelay)
            if maySpeak, let news = model.news, await MidgarBannerPresenter.present(banner(for: news, in: model), after: .zero) {
                model.newsWasTold()
            }
            isTelling = false
        }
    }

    private var maySpeak: Bool {
        Self.isInFront && !MidgarBugBoard.isOpen && !MidgarBannerPresenter.isShowing
    }

    private func banner(for news: MidgarBoardNews, in model: MidgarBoardModel) -> MidgarBanner {
        let headline = BoardVoice.headline(news)
        return MidgarBanner(
            mark: .symbol(headline.isGoodNews ? "checkmark.seal.fill" : BoardVoice.symbol(model.configuration.wording), isGoodNews: headline.isGoodNews),
            title: headline.title,
            message: headline.message,
            action: MidgarBanner.Action(title: BoardStrings.readIt) { MidgarBugBoard.open(news.conversation) },
            lifetime: Self.newsLifetime
        )
    }

    private func wake() {
        Task { [weak self, model] in
            await model?.wake()
            self?.tellNews()
        }
    }

    /// Lets the board rest while the app is away. The quick actions are seen from the Home Screen only, so this is the moment to add the board's again, in case the app has set its own since.
    private func rest() {
        model?.rest()
        #if os(iOS)
        if let screenshots {
            screenshots.stop()
            MidgarBugBoard.offerQuickAction()
        }
        #endif
        #if os(iOS) || os(visionOS) || os(tvOS)
        finishSending()
        #endif
    }

    private func watch(_ name: Notification.Name, then act: @escaping @MainActor () -> Void) {
        Task {
            for await _ in NotificationCenter.default.notifications(named: name) {
                act()
            }
        }
    }
}

// MARK: - The app's comings and goings

private extension BoardAttendant {
    #if canImport(UIKit)
    static let cameToFront = UIApplication.didBecomeActiveNotification
    static let leftFront = UIApplication.didEnterBackgroundNotification

    static var isInFront: Bool {
        UIApplication.shared.applicationState == .active
    }

    /// Asks the system for the moment it takes to send what the person just wrote. Whatever does not make it goes out at the next launch.
    func finishSending() {
        guard let model else {
            return
        }
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        let end = {
            guard task != .invalid else {
                return
            }
            app.endBackgroundTask(task)
            task = .invalid
        }
        task = app.beginBackgroundTask(withName: "midgar.board", expirationHandler: end)
        Task {
            await model.finishSending()
            end()
        }
    }
    #elseif canImport(AppKit)
    static let cameToFront = NSApplication.didBecomeActiveNotification
    static let leftFront = NSApplication.didHideNotification

    static var isInFront: Bool {
        NSApplication.shared.isActive
    }
    #endif
}
