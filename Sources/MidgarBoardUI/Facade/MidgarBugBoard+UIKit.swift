#if os(iOS) || os(visionOS) || os(tvOS)
import MidgarBoard
import MidgarCore
import MidgarUI
import UIKit

extension MidgarBugBoard {
    /// Opens the board over whatever is on screen, at the newest answer while there is one the person has not seen.
    /// - Parameter presenter: The view controller the person opened it from; whatever is in front unless given.
    public static func open(from presenter: UIViewController? = nil) {
        show(BoardEntrance(), conversation: answered, from: presenter)
    }

    #if !os(tvOS)
    /// Opens the board with words already in the field, for a place in the app that knows what the person wants to tell me about. They read them first, change them as they like, and nothing leaves before they send it.
    public static func open(from presenter: UIViewController? = nil, writing words: String) {
        show(BoardEntrance(words: words), from: presenter)
    }
    #endif

    /// Opens a conversation, for an answer the person wants to read.
    static func open(_ conversation: UUID) {
        show(BoardEntrance(door: .answer), conversation: conversation)
    }

    /// Lets the person say what they were doing when the app crashed.
    static func tell(about reply: MidgarCrashReply) {
        show(BoardEntrance(door: .crash, crash: reply.fingerprints.first))
    }

    static var isOpen: Bool {
        BoardStage.screen != nil
    }

    static func show(_ entrance: BoardEntrance, conversation: UUID? = nil, from presenter: UIViewController? = nil) {
        guard let model else {
            MidgarLog.info("the board was opened before it was installed", category: MidgarLog.Category("board"))
            return
        }
        BoardStage.show(entrance, conversation: conversation, model: model, privacyPolicy: privacyPolicy, from: presenter)
    }
}

/// The board as it is on screen, on any device with UIKit. It tells the stage whenever it leaves the screen.
@MainActor
protocol BoardScreen: UIViewController {
    /// Shows a conversation, for an answer the person chose while the board was open.
    func show(_ conversation: UUID)
}

/// Finds the place to show the board, and keeps it there until somebody closes it.
@MainActor
enum BoardStage {
    #if os(tvOS)
    private typealias Screen = BoardTVScreen
    #else
    private typealias Screen = BoardSheet
    #endif
    /// How long the board waits for a place, such as while the app is still starting after a tap on its quick action.
    private static let patience = 50
    private static let pause: Duration = .milliseconds(200)

    private static var shown: (any BoardScreen)?
    /// The window the board was put in, and the app's first screen there at the time.
    private weak static var ground: UIWindow?
    private weak static var base: UIViewController?

    /// The board while it can be seen, or something it opened over itself can.
    static var screen: (any BoardScreen)? {
        guard let shown else {
            return nil
        }
        let stack = sequence(first: shown as UIViewController, next: \.presentedViewController)
        return stack.contains { $0.isBeingPresented || $0.viewIfLoaded?.window != nil } ? shown : nil
    }

    static func show(_ entrance: BoardEntrance, conversation: UUID?, model: MidgarBoardModel, privacyPolicy: URL?, from presenter: UIViewController?) {
        if let screen {
            conversation.map(screen.show)
            return
        }
        put(above: presenter, animated: true) {
            Screen(model: model, theme: .board, privacyPolicy: privacyPolicy, entrance: entrance, conversation: conversation)
        }
    }

    /// Learns that the board left the screen. An app that changes its first screen takes away whatever stood on the old one, as many do while they start; nobody closed the board then, so it comes back as it was, with the words the person was writing.
    static func left(_ board: any BoardScreen) {
        Task {
            guard shown === board, screen == nil else {
                return
            }
            if let ground, ground.rootViewController === base {
                shown = nil
                return
            }
            board.presentingViewController?.dismiss(animated: false)
            put(above: ground?.rootViewController, animated: false) { board.presentingViewController == nil ? board : nil }
        }
    }

    /// Presents the board as soon as it is ready and something in front can take it.
    private static func put(above presenter: UIViewController?, animated: Bool, _ board: @escaping @MainActor () -> (any BoardScreen)?) {
        Task {
            for _ in 0..<patience {
                guard screen == nil else {
                    return
                }
                if let front = front(above: presenter), let new = board() {
                    shown = new
                    ground = front.view.window
                    base = ground?.rootViewController
                    front.present(new, animated: animated)
                    return
                }
                try? await Task.sleep(for: pause)
            }
        }
    }

    /// The view controller on top of everything, once it can present another. An alert cannot, and neither can one that is still coming or going.
    static func front(above presenter: UIViewController? = nil) -> UIViewController? {
        guard var top = presenter ?? window?.rootViewController else {
            return nil
        }
        while let next = top.presentedViewController {
            top = next
        }
        let isBusy = top.isBeingPresented || top.isBeingDismissed || top.transitionCoordinator != nil || top is UIAlertController
        return isBusy || top.viewIfLoaded?.window == nil ? nil : top
    }

    /// The app's own window in the scene in front, never one that floats above it, such as a banner's.
    static var window: UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first { $0.activationState == .foregroundInactive }
        let windows = scene?.windows.filter { !$0.isHidden && $0.windowLevel == .normal } ?? []
        return windows.first(where: \.isKeyWindow) ?? windows.first
    }
}
#endif

#if os(iOS)
extension MidgarBugBoard {
    /// The type of the Home Screen quick action, unlike any of the app's own.
    nonisolated static let quickAction = "com.midgarcorp.kit.board"
    /// Where the quick action keeps the conversation it announces, so that a tap finds it in an app that was not running and has not read its conversations yet.
    private static let announced = "conversation"

    /// Takes the board's quick action when the app performs one, and opens the answer when it announced one. Call it from the scene delegate's `windowScene(_:performActionFor:completionHandler:)` with every action, and handle the action yourself when it answers false. A Kids app gets false for the board's own action too, because its parental gate comes first: see ``isQuickAction(_:)``.
    @discardableResult
    public static func handle(_ item: UIApplicationShortcutItem) -> Bool {
        guard isQuickAction(item), model?.configuration.audience != .grownUps else {
            return false
        }
        if let conversation = (item.userInfo?[announced] as? String).flatMap(UUID.init) {
            open(conversation)
        } else {
            show(BoardEntrance(door: .shortcut))
        }
        return true
    }

    /// Takes the board's quick action when the app was launched with it. Call it from the scene delegate's `scene(_:willConnectTo:options:)`; the board waits until the app has something to stand on.
    @discardableResult
    public static func handle(_ options: UIScene.ConnectionOptions) -> Bool {
        options.shortcutItem.map { handle($0) } ?? false
    }

    /// Whether a quick action is the board's, for a Kids app, which asks a grown-up first and then calls ``open(from:)``.
    public nonisolated static func isQuickAction(_ item: UIApplicationShortcutItem) -> Bool {
        item.type == quickAction
    }

    /// Adds the way in to the app's quick actions, after the app's own. It says so when there is an answer to read.
    static func offerQuickAction() {
        let others = (UIApplication.shared.shortcutItems ?? []).filter { $0.type != quickAction }
        UIApplication.shared.shortcutItems = others + [quickActionItem()]
    }

    /// The quick action as it stands now. A Kids app's board never speaks up by itself, so there it only invites.
    static func quickActionItem() -> UIApplicationShortcutItem {
        let speaks = model?.configuration.audience != .grownUps
        let answer = speaks ? model?.home.threads.first { $0.unread > 0 } : nil
        let words = answer.map { BoardQuickAction.answer(in: $0, wording) } ?? .invitation(wording)
        return UIApplicationShortcutItem(type: quickAction, localizedTitle: words.title, localizedSubtitle: words.subtitle, icon: quickActionIcon, userInfo: answer.map { [announced: $0.id.uuidString as NSString] })
    }

    private static var quickActionIcon: UIApplicationShortcutIcon {
        guard wording == .bug, let ladybug = BoardQuickActionArt.name(in: BoardQuickActionArt.home, of: .main) else {
            return UIApplicationShortcutIcon(systemImageName: BoardVoice.symbol(wording))
        }
        return UIApplicationShortcutIcon(templateImageName: ladybug)
    }
}

/// The ladybug in flight on the Home Screen, larger than any symbol there and with see-through wings. `scripts/draw_quick_action.swift` draws it.
enum BoardQuickActionArt {
    /// The kit's own bundle, which holds the picture.
    static let home = Bundle.module
    private static let path = "QuickAction/Ladybug"

    /// The picture's name as the Home Screen finds it. It looks from the app's own bundle, so the name leads from there into the kit's, without the ending. Nil when the kit's bundle lies elsewhere or lacks the picture, where a name would draw a plain dot.
    static func name(in kit: Bundle, of app: Bundle) -> String? {
        let root = app.bundleURL.resolvingSymlinksInPath().path + "/"
        let home = kit.bundleURL.resolvingSymlinksInPath().path
        guard home.hasPrefix(root), kit.url(forResource: "\(path)@3x", withExtension: "png") != nil else {
            return nil
        }
        return "\(home.dropFirst(root.count))/\(path)"
    }
}

/// Asks after a screenshot whether something is wrong with it, since many people take one to show a bug and then have nowhere to send it. The picture is drawn from the app's own window, stays in memory, and goes nowhere unless the person says so.
@MainActor
final class BoardScreenshotWatch {
    /// How long the question stays.
    static let lifetime: TimeInterval = 8

    private let model: MidgarBoardModel
    private var asking: UUID?
    private var watching: Task<Void, Never>?

    init(model: MidgarBoardModel) {
        self.model = model
        watching = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: UIApplication.userDidTakeScreenshotNotification) {
                self?.taken()
            }
        }
    }

    deinit {
        watching?.cancel()
    }

    /// Takes the question back when the app leaves the screen. That is nobody's refusal.
    func stop() {
        if let asking {
            MidgarBannerPresenter.withdraw(asking)
        }
    }

    private func taken() {
        guard asking == nil, model.mayAskAboutScreenshot, !MidgarBugBoard.isOpen, !MidgarBannerPresenter.isShowing, let picture = Self.picture() else {
            return
        }
        let id = UUID()
        asking = id
        let banner = MidgarBanner(
            id: id,
            mark: .picture(picture),
            title: BoardStrings.screenshotQuestion,
            message: BoardStrings.screenshotOffer,
            action: MidgarBanner.Action(title: BoardStrings.showMarcus) {
                MidgarBugBoard.show(BoardEntrance(door: .screenshot, picture: picture.pngData()))
            },
            lifetime: Self.lifetime
        ) { [weak self] end in self?.ended(end) }
        Task {
            if await MidgarBannerPresenter.present(banner, after: .milliseconds(700)) {
                model.askedAboutScreenshot()
            } else {
                asking = nil
            }
        }
    }

    private func ended(_ end: MidgarBanner.End) {
        asking = nil
        switch end {
        case .acted: model.screenshotQuestionEnded(.taken)
        case .closed, .faded: model.screenshotQuestionEnded(.turnedDown)
        case .withdrawn: model.screenshotQuestionEnded(.interrupted)
        }
    }

    /// What the app shows right now, drawn from its windows from back to front.
    private static func picture() -> UIImage? {
        guard let scene = BoardStage.window?.windowScene else {
            return nil
        }
        let windows = scene.windows.filter { !$0.isHidden && $0.alpha > 0 }.sorted { $0.windowLevel < $1.windowLevel }
        guard let bounds = windows.first?.bounds, !bounds.isEmpty else {
            return nil
        }
        return UIGraphicsImageRenderer(bounds: bounds).image { _ in
            for window in windows {
                window.drawHierarchy(in: window.frame, afterScreenUpdates: false)
            }
        }
    }
}
#endif
