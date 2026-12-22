#if os(macOS)
import AppKit
import MidgarBoard
import MidgarUI

/// The bug board on the Mac: a window of its own beside whatever the person was doing. It opens on the first screen or on one conversation.
final class BoardMacWindow: NSWindowController {
    /// Runs once the person closed the window.
    var onClose: (() -> Void)?

    private let model: MidgarBoardModel
    private let theme: MidgarTheme
    private let privacyPolicy: URL?
    private let root = BoardMacRoot()
    private(set) var pages: [BoardMacPage] = []

    init(model: MidgarBoardModel, theme: MidgarTheme, privacyPolicy: URL?, entrance: BoardEntrance, conversation: UUID?) {
        self.model = model
        self.theme = theme
        self.privacyPolicy = privacyPolicy
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 480, height: 680), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: true)
        super.init(window: window)
        window.isReleasedWhenClosed = false
        window.autorecalculatesKeyViewLoop = true
        window.contentViewController = root
        window.setContentSize(CGSize(width: 480, height: 680))
        window.contentMinSize = CGSize(width: 380, height: 460)
        window.backgroundColor = theme.nsBackground
        window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("MidgarBugBoard")
        window.toolbar = makeToolbar()
        window.toolbarStyle = .unified
        root.onBack = { [weak self] in self?.goBack() }
        go(to: [homePage(entrance)] + (conversation.map { [conversationPage($0, isFresh: false)] } ?? []), animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Shows a conversation, for an answer the person clicked while the board was open.
    func show(_ conversation: UUID) {
        guard (pages.last as? BoardMacConversationPage)?.id != conversation else {
            return
        }
        go(to: Array(pages.prefix(1)) + [conversationPage(conversation, isFresh: false)])
    }
}

// MARK: - The pages

private extension BoardMacWindow {
    func homePage(_ entrance: BoardEntrance) -> BoardMacPage {
        let page = BoardMacHomePage(model: model, theme: theme, entrance: entrance)
        page.title = BoardVoice.wayIn(model.configuration.wording)
        page.onBegan = { [weak self] id in self?.begin(id) }
        page.onOpen = { [weak self] id in self?.show(id) }
        page.onFacts = { [weak self] report in self?.showFacts(of: report) }
        return page
    }

    func conversationPage(_ id: UUID, isFresh: Bool) -> BoardMacPage {
        let page = BoardMacConversationPage(model: model, theme: theme, id: id, isFresh: isFresh)
        page.title = BoardStrings.yourReport
        page.onStartedOver = { [weak self] new in self?.begin(new) }
        page.onGone = { [weak self, weak page] in
            guard let self, let page, pages.contains(page) else { return }
            go(to: Array(pages.prefix(1)))
        }
        return page
    }

    /// Goes to the conversation just begun. It lies on the first screen, whatever was open before.
    func begin(_ id: UUID) {
        go(to: Array(pages.prefix(1)) + [conversationPage(id, isFresh: true)])
    }

    func showFacts(of report: BoardFactsSubject) {
        let isForKids = model.configuration.audience == .grownUps
        go(to: pages + [BoardMacFactsPage(model: model, theme: theme, subject: report, privacyPolicy: isForKids ? nil : privacyPolicy)])
    }

    @objc func goBack() {
        guard pages.count > 1 else {
            return
        }
        go(to: pages.dropLast())
    }

    func go(to new: [BoardMacPage], animated: Bool = true) {
        pages = new
        guard let page = new.last else {
            return
        }
        root.show(page, animated: animated)
        window?.title = page.title ?? ""
        updateToolbar()
    }
}

extension BoardMacWindow: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        onClose?()
    }
}

// MARK: - The toolbar

private extension NSToolbarItem.Identifier {
    static let boardBack = NSToolbarItem.Identifier("midgar.board.back")
    static let boardMore = NSToolbarItem.Identifier("midgar.board.more")
}

extension BoardMacWindow: NSToolbarDelegate {
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.boardBack, .flexibleSpace, .boardMore]
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace]
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        switch identifier {
        case .boardBack:
            let item = NSToolbarItem(itemIdentifier: identifier)
            item.image = NSImage(systemSymbolName: "chevron.backward", accessibilityDescription: BoardStrings.back)
            item.label = BoardStrings.back
            item.toolTip = BoardStrings.back
            item.isNavigational = true
            item.isBordered = true
            item.target = self
            item.action = #selector(goBack)
            return item
        case .boardMore:
            let item = NSMenuToolbarItem(itemIdentifier: identifier)
            item.image = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: BoardStrings.more)
            item.label = BoardStrings.more
            item.toolTip = BoardStrings.more
            item.showsIndicator = false
            let menu = NSMenu()
            menu.delegate = self
            item.menu = menu
            return item
        default:
            return nil
        }
    }

    /// The window's toolbar. AppKit keeps toolbars of one name alike, so each window's has a name of its own.
    private func makeToolbar() -> NSToolbar {
        let toolbar = NSToolbar(identifier: "midgar.board.\(UUID().uuidString)")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        return toolbar
    }

    /// Shows the way back wherever there is one, and the menu beside a conversation.
    private func updateToolbar() {
        set(.boardBack, isShown: pages.count > 1, at: 0)
        set(.boardMore, isShown: pages.last is BoardMacConversationPage, at: window?.toolbar?.items.count ?? 0)
    }

    private func set(_ identifier: NSToolbarItem.Identifier, isShown: Bool, at place: Int) {
        guard let toolbar = window?.toolbar else {
            return
        }
        let index = toolbar.items.firstIndex { $0.itemIdentifier == identifier }
        if isShown, index == nil {
            toolbar.insertItem(withItemIdentifier: identifier, at: place)
        } else if !isShown, let index {
            toolbar.removeItem(at: index)
        }
    }
}

extension BoardMacWindow: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let page = pages.last as? BoardMacConversationPage, let conversation = model.conversation(page.id) else {
            return
        }
        if let context = conversation.context, !BoardVoice.facts(context).isEmpty {
            menu.addItem(BoardMacMenuItem(BoardStrings.whatWentAlong, symbol: "info.circle") { [weak self] in self?.showFacts(of: .sent(context)) })
        }
        let isOn = model.helper == .on
        if model.offersHelper {
            let item = BoardMacMenuItem(BoardStrings.letHelperAnswer, symbol: "sparkles") { [weak page] in page?.rowLetsHelper(!isOn) }
            item.state = isOn ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(BoardMacMenuItem(BoardStrings.deleteConversation, symbol: "trash") { [weak self, weak page] in
            page?.confirmDeletion {
                guard let id = page?.id else { return }
                self?.model.delete(id)
            }
        })
    }
}

/// A menu item that runs a closure.
@MainActor
final class BoardMacMenuItem: NSMenuItem {
    private let act: @MainActor () -> Void

    init(_ title: String, symbol: String? = nil, action: @escaping @MainActor () -> Void) {
        act = action
        super.init(title: title, action: #selector(chosen), keyEquivalent: "")
        target = self
        image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    @objc private func chosen() {
        act()
    }
}

// MARK: - The stage

/// Holds the page on screen and fades from one to the next.
final class BoardMacRoot: NSViewController {
    var onBack: (() -> Void)?
    private var shown: NSViewController?

    override func loadView() {
        let view = BoardMacRootView(frame: CGRect(x: 0, y: 0, width: 480, height: 680))
        view.onBack = { [weak self] in self?.onBack?() }
        self.view = view
    }

    /// Shows a page over the one before, which leaves once it is covered, unless the person went back to it in the meantime.
    func show(_ page: NSViewController, animated: Bool) {
        let old = children.filter { $0 !== page }
        shown = page
        if page.parent == nil {
            addChild(page)
        }
        page.view.frame = view.bounds
        page.view.autoresizingMask = [.width, .height]
        view.addSubview(page.view)
        guard animated, view.window != nil else {
            old.forEach(Self.remove)
            return
        }
        page.view.alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            page.view.animator().alphaValue = 1
        } completionHandler: {
            MainActor.assumeIsolated { [self] in
                old.filter { $0 !== shown }.forEach(Self.remove)
            }
        }
    }

    private static func remove(_ page: NSViewController) {
        page.view.removeFromSuperview()
        page.removeFromParent()
    }
}

/// Goes back with Command and the left bracket, as every browser of pages on the Mac does.
final class BoardMacRootView: NSView {
    var onBack: (() -> Void)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, event.charactersIgnoringModifiers == "[" else {
            return super.performKeyEquivalent(with: event)
        }
        onBack?()
        return true
    }
}

/// Shows one picture in a window of its own, as large as it is or as the screen allows.
@MainActor
enum BoardMacPictureWindow {
    private static var shown: NSWindow?

    static func show(_ image: NSImage, pixels: CGSize, title: String, over parent: NSWindow?) {
        let screen = parent?.screen ?? NSScreen.main
        let room = screen?.visibleFrame.insetBy(dx: 50, dy: 60).size ?? CGSize(width: 900, height: 700)
        let density = screen?.backingScaleFactor ?? 2
        let full = CGSize(width: max(1, pixels.width / density), height: max(1, pixels.height / density))
        let scale = min(1, room.width / full.width, room.height / full.height)
        let size = CGSize(width: max(200, full.width * scale), height: max(160, full.height * scale))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.title = title
        let view = NSImageView(image: image)
        view.imageScaling = .scaleProportionallyUpOrDown
        view.setAccessibilityLabel(title)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        window.contentView = view
        window.setContentSize(size)
        window.center()
        shown?.close()
        shown = window
        window.makeKeyAndOrderFront(nil)
    }
}
#endif
