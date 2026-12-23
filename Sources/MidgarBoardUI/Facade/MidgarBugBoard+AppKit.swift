#if os(macOS)
import AppKit
import MidgarBoard
import MidgarCore
import MidgarUI

extension MidgarBugBoard {
    /// Opens the board in a window of its own, at the newest answer while there is one the person has not seen.
    public static func open() {
        show(BoardEntrance(), conversation: answered)
    }

    /// Opens the board with words already in the field, for a place in the app that knows what the person wants to tell me about. They read them first, change them as they like, and nothing leaves before they send it.
    public static func open(writing words: String) {
        show(BoardEntrance(words: words))
    }

    /// Opens a conversation, for an answer the person wants to read.
    static func open(_ conversation: UUID) {
        show(BoardEntrance(door: .answer), conversation: conversation)
    }

    /// Lets the person say what they were doing when the app crashed.
    static func tell(about reply: MidgarCrashReply) {
        show(BoardEntrance(door: .crash, crash: reply.fingerprints.first))
    }

    static var isOpen: Bool {
        BoardMacStation.window?.window?.isVisible == true
    }

    static func show(_ entrance: BoardEntrance, conversation: UUID? = nil) {
        guard let model else {
            MidgarLog.info("the board was opened before it was installed", category: MidgarLog.Category("board"))
            return
        }
        BoardMacStation.show(entrance, conversation: conversation, model: model, privacyPolicy: privacyPolicy)
    }

    /// Puts the way in at the end of the app's Help menu, unless it is there already.
    static func offerMenuItem() {
        guard let menu = NSApplication.shared.helpMenu, !menu.items.contains(where: { $0.identifier == BoardMacStation.menuItem }) else {
            return
        }
        let item = BoardMacMenuItem("\(title)…") { show(BoardEntrance(door: .menu)) }
        item.identifier = BoardMacStation.menuItem
        menu.addItem(item)
    }
}

/// Keeps hold of the board's window while it is open.
@MainActor
enum BoardMacStation {
    static let menuItem = NSUserInterfaceItemIdentifier("midgar.board")
    private(set) static var window: BoardMacWindow?

    static func show(_ entrance: BoardEntrance, conversation: UUID?, model: MidgarBoardModel, privacyPolicy: URL?) {
        if let window {
            conversation.map(window.show)
            window.window?.deminiaturize(nil)
            window.window?.makeKeyAndOrderFront(nil)
            return
        }
        let new = BoardMacWindow(model: model, theme: .board, privacyPolicy: privacyPolicy, entrance: entrance, conversation: conversation)
        new.onClose = { window = nil }
        window = new
        new.showWindow(nil)
        NSApplication.shared.activate(ignoringOtherApps: false)
    }
}
#endif
