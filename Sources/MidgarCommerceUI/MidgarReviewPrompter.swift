import Foundation
import MidgarCommerce
import MidgarCore
import MidgarOffers
import StoreKit
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Asks StoreKit for a rating at the end of a good moment, when ``MidgarReviewPolicy`` agrees and nothing else is going on.
///
/// Report each moment with ``note(_:from:)`` as its episode ends, passing the screen it ended on. When the policy says yes, the prompter waits a beat (two seconds, as Apple's own sample does) so that screen has settled, then checks everything again: the app still in front, that screen still showing with nothing presented over it and nothing moving, and the policy still yes, so a failure or a paywall during the beat stops it. Only then does it record the ask and call StoreKit. A moment that loses its calm is dropped, never kept for later: an ask that lands on the wrong screen costs more than one that waits for the next good moment.
///
/// A run of the app in which an offer's ribbon was out asks for nothing: one ask is enough.
///
/// It also counts visits for the policy: ``start()`` counts the launch, and each return to the app after ``MidgarReviewPolicy/visitGapMinutes`` away counts another.
///
/// Apple TV has no rating prompt, so there the prompter only records moments.
@MainActor
public final class MidgarReviewPrompter {
    /// How long after a moment the prompter looks again before asking.
    public static let beat: Duration = .seconds(2)

    public let policy: MidgarReviewPolicy
    private let beat: Duration
    private var pending: Task<Void, Never>?
    private var visits: VisitObservation?

    /// Runs right after each ask, for an app that keeps its own offers out of a session that asked for a rating.
    public var onAsk: (() -> Void)?

    public init(policy: MidgarReviewPolicy, beat: Duration = MidgarReviewPrompter.beat) {
        self.policy = policy
        self.beat = beat
    }

    /// Counts visits from now on: this launch once the app comes to the front, and every return after a while away. A launch into the background, such as a background task, is no visit. Call it once at launch; later calls do nothing.
    public func start() {
        guard visits == nil else {
            return
        }
        visits = VisitObservation(policy: policy)
        if Self.appIsInFront {
            policy.beginSession()
        }
    }

    /// True when the app is already in front, so the activation that counts a visit has passed: `start()` was called after launch.
    private static var appIsInFront: Bool {
        #if canImport(UIKit)
        UIApplication.shared.applicationState == .active
        #elseif canImport(AppKit)
        NSApp?.isActive ?? false
        #endif
    }

    #if canImport(UIKit)
    /// Reports a moment as its episode ends and asks for a rating a beat later when everything allows it.
    ///
    /// - Parameters:
    ///   - moment: What just happened and how much it carries.
    ///   - anchor: The screen the moment ended on. The ask waits until it is still in a window, at the top of what is presented and not moving. Without one, nothing may be presented over the key window's root, which suits a SwiftUI app.
    public func note(_ moment: MidgarReviewMoment, from anchor: UIViewController? = nil) {
        guard schedulesAsk(after: moment) else {
            return
        }
        let usesAnchor = anchor != nil
        pending = Task { [weak self, weak anchor] in
            try? await Task.sleep(for: self?.beat ?? MidgarReviewPrompter.beat)
            guard let self, !Task.isCancelled else {
                return
            }
            self.pending = nil
            self.askIfCalm(anchor: anchor, usesAnchor: usesAnchor)
        }
    }
    #elseif canImport(AppKit)
    /// Reports a moment as its episode ends and asks for a rating a beat later when everything allows it.
    ///
    /// - Parameters:
    ///   - moment: What just happened and how much it carries.
    ///   - anchor: The view controller the moment ended in. The ask waits until its window is key with no sheet over it. Without one, the key window's content view controller is used.
    public func note(_ moment: MidgarReviewMoment, from anchor: NSViewController? = nil) {
        guard schedulesAsk(after: moment) else {
            return
        }
        let usesAnchor = anchor != nil
        pending = Task { [weak self, weak anchor] in
            try? await Task.sleep(for: self?.beat ?? MidgarReviewPrompter.beat)
            guard let self, !Task.isCancelled else {
                return
            }
            self.pending = nil
            self.askIfCalm(anchor: anchor, usesAnchor: usesAnchor)
        }
    }
    #endif

    /// Drops an ask that is waiting for its beat. For something the prompter cannot see starting on the moment's screen, such as a press on a hold-to-talk button, which the prompt must never cover.
    public func cancelPending() {
        guard let pending else {
            return
        }
        pending.cancel()
        self.pending = nil
        MidgarLog.info("review: not asked, the app's own work began in the beat", category: .commerce)
    }

    /// Tells the policy about the moment and decides whether a beat should start: only when the policy says yes, the platform can ask and no other ask is already waiting.
    private func schedulesAsk(after moment: MidgarReviewMoment) -> Bool {
        let decision = policy.noteMoment(moment)
        let label = "\(moment.kind.rawValue) \(moment.strength)"
        guard decision == .prompt else {
            MidgarLog.info("review: \(label) moment, \(decision)", category: .commerce)
            return false
        }
        #if os(tvOS)
        MidgarLog.info("review: \(label) moment, Apple TV has no rating prompt", category: .commerce)
        return false
        #else
        guard !MidgarOffers.hasSpokenUp else {
            MidgarLog.info("review: \(label) moment, an offer's ribbon was out in this run", category: .commerce)
            return false
        }
        guard pending == nil else {
            MidgarLog.info("review: \(label) moment, an ask is already waiting", category: .commerce)
            return false
        }
        MidgarLog.info("review: \(label) moment, asking after the beat if all is calm", category: .commerce)
        return true
        #endif
    }

    /// Asks the policy again after the beat, since a failure or a paywall may have come in between.
    private func policyStillAgrees() -> Bool {
        let decision = policy.evaluate()
        guard decision == .prompt else {
            MidgarLog.info("review: not asked, the policy changed its mind in the beat: \(decision)", category: .commerce)
            return false
        }
        return true
    }

    /// Records the ask, then makes it.
    private func ask(_ request: () -> Void) {
        policy.notePrompted()
        MidgarLog.info("review: asked", category: .commerce)
        request()
        onAsk?()
    }

    #if canImport(UIKit)
    /// The last check before the ask: the policy still agrees, the scene is in front, and the screen the moment ended on is still the one showing.
    private func askIfCalm(anchor: UIViewController?, usesAnchor: Bool) {
        guard policyStillAgrees() else {
            return
        }
        guard let window = usesAnchor ? anchor?.viewIfLoaded?.window : Self.keyWindow(),
              let scene = window.windowScene
        else {
            MidgarLog.info("review: not asked, the screen the moment ended on is gone", category: .commerce)
            return
        }
        guard scene.activationState == .foregroundActive, window.isKeyWindow else {
            MidgarLog.info("review: not asked, the app is not in front", category: .commerce)
            return
        }
        guard Self.isCalm(window: window, anchor: usesAnchor ? anchor : nil) else {
            MidgarLog.info("review: not asked, something is presented or moving over the screen", category: .commerce)
            return
        }
        #if os(tvOS)
        return
        #else
        ask { AppStore.requestReview(in: scene) }
        #endif
    }

    /// The key window among the scenes in front, for a moment reported without a screen. An iPad or a Vision Pro can hold several of the app's scenes in front at once, and only one of them has the key window.
    private static func keyWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
    }

    /// True when nothing is presented over the screen and nothing is moving: with an anchor, the anchor sits in the topmost presented layer with nothing over it; without one, nothing is presented over the root.
    private static func isCalm(window: UIWindow, anchor: UIViewController?) -> Bool {
        guard let root = window.rootViewController else {
            return false
        }
        var topmost = root
        while let presented = topmost.presentedViewController {
            topmost = presented
        }
        guard !topmost.isBeingPresented, !topmost.isBeingDismissed, topmost.transitionCoordinator == nil else {
            return false
        }
        guard let anchor else {
            return topmost === root
        }
        guard anchor.presentedViewController == nil, anchor.transitionCoordinator == nil else {
            return false
        }
        return descends(anchor, from: topmost)
    }

    /// True when `controller` is `ancestor` or one of its children, however deep.
    private static func descends(_ controller: UIViewController, from ancestor: UIViewController) -> Bool {
        var current: UIViewController? = controller
        while let candidate = current {
            if candidate === ancestor {
                return true
            }
            current = candidate.parent
        }
        return false
    }
    #elseif canImport(AppKit)
    /// The last check before the ask: the policy still agrees, the app is active with no modal session, and the window the moment ended in is key with no sheet over it.
    private func askIfCalm(anchor: NSViewController?, usesAnchor: Bool) {
        guard policyStillAgrees() else {
            return
        }
        guard NSApp.isActive, NSApp.modalWindow == nil else {
            MidgarLog.info("review: not asked, the app is not in front or a modal window is open", category: .commerce)
            return
        }
        guard let controller = usesAnchor ? anchor : NSApp.keyWindow?.contentViewController,
              let window = controller.view.window,
              window.isKeyWindow,
              window.attachedSheet == nil
        else {
            MidgarLog.info("review: not asked, the window the moment ended in is not key or has a sheet", category: .commerce)
            return
        }
        ask { AppStore.requestReview(in: controller) }
    }
    #endif
}

/// Counts returns to the app as visits for as long as it lives: leaving the app marks the time, and becoming active again after ``MidgarReviewPolicy/visitGapMinutes`` counts a visit. Resigning active marks the time too, so Control Center or a system alert never reads as a long absence.
///
/// It is `@unchecked Sendable` because its tokens are written once, in the initializer.
private final class VisitObservation: @unchecked Sendable {
    private var tokens: [any NSObjectProtocol] = []

    init(policy: MidgarReviewPolicy) {
        let center = NotificationCenter.default
        #if canImport(UIKit)
        let active = UIApplication.didBecomeActiveNotification
        let resigned = UIApplication.willResignActiveNotification
        #elseif canImport(AppKit)
        let active = NSApplication.didBecomeActiveNotification
        let resigned = NSApplication.didResignActiveNotification
        #endif
        tokens = [
            center.addObserver(forName: active, object: nil, queue: nil) { _ in policy.beginSession() },
            center.addObserver(forName: resigned, object: nil, queue: nil) { _ in policy.noteLeft() },
        ]
    }

    deinit {
        for token in tokens {
            NotificationCenter.default.removeObserver(token)
        }
    }
}
