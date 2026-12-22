import Foundation
import MidgarCore
import Testing
@testable import MidgarUI

/// The waits are timed by the tests' own limit, not by a clock: the render tests hold the main thread for ten seconds in a full run.
@Suite(.timeLimit(.minutes(1))) @MainActor struct CrashReplyBannerWaitTests {
    @Test func theWaitForTheFrontEndsByItselfWhenTheAppNeverComesForward() async {
        let front = await MidgarCrashReplyBanner.waitForFront(after: Notification.Name("CrashReplyBannerWaitTests.never"), within: .milliseconds(200)) { false }
        #expect(!front)
    }

    /// The wait would last ten minutes, so within the limit only the app coming forward can end it.
    @Test func theWaitEndsWhenTheAppComesForward() async {
        let name = Notification.Name("CrashReplyBannerWaitTests.front")
        let isFront = FrontFlag()
        let poster = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(100))
            isFront.value = true
            NotificationCenter.default.post(name: name, object: nil)
        }
        let front = await MidgarCrashReplyBanner.waitForFront(after: name, within: .seconds(600)) { isFront.value }
        await poster.value
        #expect(front)
    }

    @Test func anAppAlreadyInFrontDoesNotWait() async {
        #expect(await MidgarCrashReplyBanner.waitForFront(after: Notification.Name("CrashReplyBannerWaitTests.now"), within: .seconds(10)) { true })
    }
}

@MainActor private final class FrontFlag {
    var value = false
}

@Suite @MainActor struct CrashReplyBannerContentTests {
    private let store = URL(string: "https://apps.apple.com/app/id6787493695")!

    @Test func eachReplySaysWhatHappenedInTheDevelopersOwnWords() {
        let received = MidgarCrashReplyBanner.content(for: MidgarCrashReply(fault: .crash, news: .received))
        #expect(received.title == "I got your crash report")
        #expect(received.message == "Sorry the app crashed. I'm working on a fix.")
        #expect(received.action == nil)
        #expect(!received.isGoodNews)

        let frozen = MidgarCrashReplyBanner.content(for: MidgarCrashReply(fault: .hang, news: .received))
        #expect(frozen.title == "I got your freeze report")
        #expect(frozen.message == "Sorry the app froze. I'm working on a fix.")

        let here = MidgarCrashReplyBanner.content(for: MidgarCrashReply(fault: .crash, news: .fixedHere(version: "2.2")))
        #expect(here.title == "Fixed in this version")
        #expect(here.message == "The crash you ran into is fixed. Thanks for your patience.")
        #expect(here.isGoodNews)
        #expect(here.action == nil)

        let update = MidgarCrashReplyBanner.content(for: MidgarCrashReply(fault: .hang, news: .fixedInUpdate(version: "2.2.1", storeURL: store)))
        #expect(update.title == "Fixed in version 2.2.1")
        #expect(update.message == "The freeze you ran into is fixed. Update to get the fix.")
        #expect(update.action == store)
        #expect(update.lifetime > here.lifetime)
    }

    @Test func installingHandsMidgarSignalsThePresenter() {
        let before = MidgarCrashReplyPresenter.current
        defer { MidgarCrashReplyPresenter.current = before }
        MidgarCrashReplyPresenter.current = nil
        MidgarCrashReplyBanner.install()
        #expect(MidgarCrashReplyPresenter.current != nil)
    }
}

#if os(iOS)
import UIKit

/// Look at the PNGs `MIDGAR_SNAPSHOT_DIR` collects: "not blank" is not a pass. A layer render draws no Liquid Glass, so the glass is drawn as the system's thin material here.
@Suite(.serialized) @MainActor struct CrashReplyBannerRenderTests {
    private let store = URL(string: "https://apps.apple.com/app/id6787493695")!

    @Test func rendersEveryReplyOnAPhone() throws {
        let replies: [(String, MidgarCrashReply)] = [
            ("received", MidgarCrashReply(fault: .crash, news: .received)),
            ("fixed-here", MidgarCrashReply(fault: .hang, news: .fixedHere(version: "2.2"))),
            ("fixed-update", MidgarCrashReply(fault: .crash, news: .fixedInUpdate(version: "2.2.1", storeURL: store)))
        ]
        for (name, reply) in replies {
            for dark in [false, true] {
                let data = try render(reply, size: CGSize(width: 393, height: 852), dark: dark, name: "phone-\(name)")
                #expect(data.count > 1_000)
            }
        }
    }

    @Test func staysReadableAtTheLargestTextSizeAndNarrowOnAWideWindow() throws {
        let reply = MidgarCrashReply(fault: .crash, news: .fixedInUpdate(version: "2.2.1", storeURL: store))
        _ = try render(reply, size: CGSize(width: 393, height: 852), dark: false, name: "phone-accessibility", category: .accessibilityLarge)
        _ = try render(reply, size: CGSize(width: 1194, height: 834), dark: true, name: "ipad-landscape")
    }

    /// Paints the banner's material as a flat surface, since a layer render draws no blur, so the snapshot shows where the banner ends.
    private func showBounds(of banner: UIView, dark: Bool) {
        let surface = banner.subviews.compactMap { $0 as? UIVisualEffectView }.first
        surface?.backgroundColor = dark ? UIColor(white: 0.17, alpha: 1) : .white
    }

    private func render(_ reply: MidgarCrashReply, size: CGSize, dark: Bool, name: String, category: UIContentSizeCategory = .large) throws -> Data {
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.overrideUserInterfaceStyle = dark ? .dark : .light
        window.backgroundColor = dark ? .black : UIColor(white: 0.93, alpha: 1)
        let banner = MidgarCrashReplyView(content: MidgarCrashReplyBanner.content(for: reply), theme: .current, effect: UIBlurEffect(style: .systemThinMaterial))
        let host = MidgarCrashReplyHostController(banner: banner)
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        if #available(iOS 17.0, *) {
            host.traitOverrides.preferredContentSizeCategory = category
        }
        banner.alpha = 1
        showBounds(of: banner, dark: dark)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(size: size).image { context in
            window.layer.render(in: context.cgContext)
        }
        let data = try #require(image.pngData())
        if let path = ProcessInfo.processInfo.environment["MIDGAR_SNAPSHOT_DIR"], !path.isEmpty {
            let directory = URL(fileURLWithPath: path, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: directory.appendingPathComponent("crash-reply-\(name)-\(dark ? "dark" : "light").png"))
        }
        return data
    }
}
#endif
