import Foundation
import MidgarCore
import Testing
@testable import MidgarUI

/// The waits are timed by the tests' own limit, not by a clock: the render tests hold the main thread for ten seconds in a full run.
@Suite(.timeLimit(.minutes(1))) @MainActor struct CrashReplyBannerWaitTests {
    @Test func theWaitForTheFrontEndsByItselfWhenTheAppNeverComesForward() async {
        let front = await MidgarBannerPresenter.waitForFront(after: Notification.Name("CrashReplyBannerWaitTests.never"), within: .milliseconds(200)) { false }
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
        let front = await MidgarBannerPresenter.waitForFront(after: name, within: .seconds(600)) { isFront.value }
        await poster.value
        #expect(front)
    }

    @Test func anAppAlreadyInFrontDoesNotWait() async {
        #expect(await MidgarBannerPresenter.waitForFront(after: Notification.Name("CrashReplyBannerWaitTests.now"), within: .seconds(10)) { true })
    }
}

@MainActor private final class FrontFlag {
    var value = false
}

private extension MidgarBanner {
    var bringsGoodNews: Bool {
        if case .symbol(_, isGoodNews: true) = mark { true } else { false }
    }
}

/// Serialized because the hook the bug board fills is one for the whole app.
@Suite(.serialized) @MainActor struct CrashReplyBannerContentTests {
    private let store = URL(string: "https://apps.apple.com/app/id6787493695")!

    @Test func eachReplySaysWhatHappenedInTheDevelopersOwnWords() {
        let received = MidgarCrashReplyBanner.banner(for: MidgarCrashReply(fault: .crash, news: .received))
        #expect(received.title == "I got your crash report")
        #expect(received.message == "Sorry the app crashed. I'm working on a fix.")
        #expect(received.action == nil)
        #expect(!received.bringsGoodNews)

        let frozen = MidgarCrashReplyBanner.banner(for: MidgarCrashReply(fault: .hang, news: .received))
        #expect(frozen.title == "I got your freeze report")
        #expect(frozen.message == "Sorry the app froze. I'm working on a fix.")

        let here = MidgarCrashReplyBanner.banner(for: MidgarCrashReply(fault: .crash, news: .fixedHere(version: "2.2")))
        #expect(here.title == "Fixed in this version")
        #expect(here.message == "The crash you ran into is fixed. Thanks for your patience.")
        #expect(here.bringsGoodNews)
        #expect(here.action == nil)

        let update = MidgarCrashReplyBanner.banner(for: MidgarCrashReply(fault: .hang, news: .fixedInUpdate(version: "2.2.1", storeURL: store)))
        #expect(update.title == "Fixed in version 2.2.1")
        #expect(update.message == "The freeze you ran into is fixed. Update to get the fix.")
        #expect(update.action?.title == "Update")
        #expect(update.lifetime > here.lifetime)
    }

    @Test func aReportThatArrivedAsksWhatHappenedOnceSomethingCanTakeTheAnswer() throws {
        let reply = MidgarCrashReply(fault: .crash, news: .received)
        #expect(MidgarCrashReplyBanner.banner(for: reply).action == nil)

        var told: [MidgarCrashReply] = []
        MidgarCrashReplyBanner.tellMore = { told.append($0) }
        defer { MidgarCrashReplyBanner.tellMore = nil }
        let action = try #require(MidgarCrashReplyBanner.banner(for: reply).action)
        #expect(action.title == "Tell Me What Happened")
        action.perform()
        #expect(told == [reply])
        #expect(MidgarCrashReplyBanner.banner(for: MidgarCrashReply(fault: .crash, news: .fixedHere(version: "2.2"))).action == nil)
    }

    @Test func installingHandsMidgarSignalsThePresenter() {
        let before = MidgarCrashReplyPresenter.current
        defer { MidgarCrashReplyPresenter.current = before }
        MidgarCrashReplyPresenter.current = nil
        MidgarCrashReplyBanner.install()
        #expect(MidgarCrashReplyPresenter.current != nil)
    }
}

@Suite(.timeLimit(.minutes(1))) @MainActor struct BannerTimerTests {
    @MainActor private final class Ends {
        var count = 0
        var isUnhurried = false
    }

    private func timer(_ ends: Ends) -> MidgarBannerTimer {
        MidgarBannerTimer(lifetime: .milliseconds(40), isUnhurried: { ends.isUnhurried }, onEnd: { ends.count += 1 })
    }

    @Test func runsOutWhenNobodyIsBusyWithTheBanner() async throws {
        let ends = Ends()
        let timer = timer(ends)
        timer.start()
        while ends.count == 0 { try await Task.sleep(for: .milliseconds(5)) }
        try await Task.sleep(for: .milliseconds(120))
        #expect(ends.count == 1)
    }

    @Test func waitsForEverythingThatHoldsItAndThenStartsAgain() async throws {
        let ends = Ends()
        let timer = timer(ends)
        timer.start()
        timer.hold(.touch, true)
        timer.hold(.pointer, true)
        timer.hold(.touch, false)
        try await Task.sleep(for: .milliseconds(160))
        #expect(ends.count == 0)
        timer.hold(.pointer, false)
        while ends.count == 0 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(ends.count == 1)
    }

    @Test func neverRunsOutForSomeoneWhoHearsTheScreen() async throws {
        let ends = Ends()
        ends.isUnhurried = true
        let timer = timer(ends)
        timer.start()
        try await Task.sleep(for: .milliseconds(200))
        #expect(ends.count == 0)
        ends.isUnhurried = false
        while ends.count == 0 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(ends.count == 1)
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

    @Test func asksWhatHappenedAtEveryTextSize() throws {
        MidgarCrashReplyBanner.tellMore = { _ in }
        defer { MidgarCrashReplyBanner.tellMore = nil }
        let reply = MidgarCrashReply(fault: .crash, news: .received)
        _ = try render(reply, size: CGSize(width: 393, height: 852), dark: false, name: "phone-tell-more")
        _ = try render(reply, size: CGSize(width: 320, height: 568), dark: true, name: "phone-tell-more-largest", category: .accessibilityExtraExtraExtraLarge)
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
        let banner = MidgarBannerView(banner: MidgarCrashReplyBanner.banner(for: reply), theme: .current, effect: UIBlurEffect(style: .systemThinMaterial))
        let host = MidgarBannerHostController(banner: banner)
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

#if os(macOS)
import AppKit

/// Look at the PNGs `MIDGAR_SNAPSHOT_DIR` collects. A cached display draws no blur, so the banner stands on the window's plain ground here.
@Suite(.serialized) @MainActor struct CrashReplyBannerMacRenderTests {
    private let reply = MidgarCrashReply(fault: .crash, news: .received)

    private func banner(accent: MidgarColor) -> MidgarBannerNSView {
        MidgarCrashReplyBanner.tellMore = { _ in }
        defer { MidgarCrashReplyBanner.tellMore = nil }
        return MidgarBannerNSView(banner: MidgarCrashReplyBanner.banner(for: reply), theme: MidgarTheme(accent: accent))
    }

    @Test(arguments: [("orange", UInt32(0xE9632B)), ("gold", 0xF2C14E), ("blue", 0x2B59E9)])
    func theButtonReadsWellOnEveryAccent(name: String, accent: UInt32) throws {
        for isDark in [false, true] {
            let view = banner(accent: MidgarColor(lightHex: accent, darkHex: accent))
            view.alphaValue = 1
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 420, height: 120), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
            window.contentView = view
            view.layoutSubtreeIfNeeded()
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let data = try #require(bitmap.representation(using: .png, properties: [:]))
            #expect(data.count > 1_000)
            if let path = ProcessInfo.processInfo.environment["MIDGAR_SNAPSHOT_DIR"], !path.isEmpty {
                try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
                try data.write(to: URL(fileURLWithPath: path).appendingPathComponent("banner-mac-\(name)-\(isDark ? "dark" : "light").png"))
            }
        }
    }

    /// The picture beside the words is a control, and its cell would be read as "Checkmark" or the like.
    @Test func aScreenReaderStopsAtTheWordsAndTheButtonsOnly() {
        let view = banner(accent: MidgarColor(lightHex: 0xE9632B, darkHex: 0xE9632B))
        var silent = 0
        var pictures: [NSView] = [view]
        while let next = pictures.popLast() {
            pictures += next.subviews
            if let picture = next as? NSImageView {
                #expect(picture.cell?.isAccessibilityElement() == false)
                silent += 1
            }
        }
        #expect(silent == 1)
    }
}
#endif
