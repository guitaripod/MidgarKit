import Foundation
import MidgarBoard
import MidgarUI

/// What the way in says right now: that somebody listens, or that an answer waits.
struct BoardInvitation: Equatable {
    let title: String
    let detail: String
    let action: String
    /// How many conversations have an answer the person has not seen.
    let unread: Int

    var isAnswer: Bool {
        unread > 0
    }

    var spoken: String {
        BoardVoice.sentences([title, detail])
    }

    @MainActor
    static var now: BoardInvitation {
        invitation(of: MidgarBugBoard.model, wording: MidgarBugBoard.wording)
    }

    @MainActor
    static func invitation(of model: MidgarBoardModel?, wording: MidgarBoardConfiguration.Wording) -> BoardInvitation {
        guard let model, let answered = model.home.threads.first(where: { $0.unread > 0 }) else {
            return BoardInvitation(title: wording == .bug ? BoardStrings.cardBug : BoardStrings.cardProblem, detail: BoardStrings.cardOffer, action: BoardStrings.writeToMe, unread: 0)
        }
        let isMarcus = answered.last?.author != .helper
        let words = answered.last.map { BoardMarkup.words(of: $0.text) }.flatMap { $0.allSatisfy(\.isWhitespace) ? nil : $0 }
        return BoardInvitation(
            title: isMarcus ? BoardStrings.marcusAnswered : BoardStrings.helperAnswered,
            detail: BoardVoice.oneLine(words ?? BoardVoice.opening(answered.opening), limit: 90),
            action: BoardStrings.readAnswer,
            unread: model.unread
        )
    }
}

/// The colours of the card, a green clearing under the night of the Midgar portal's own.
enum BoardCardPalette {
    static let top = MidgarColor(lightHex: 0x1E6B4C, darkHex: 0x0F3B2B)
    static let bottom = MidgarColor(lightHex: 0x0F4735, darkHex: 0x082219)
    static let action = MidgarColor(lightHex: 0x0F4735, darkHex: 0x0F3B2B)
}

extension MidgarBugBoard {
    /// The board's entry in a ``MidgarSidebar``: the small card, which the sidebar stands at its foot whatever section lists it, and which says by itself when I answered. Give every tap to ``open(sidebarItem:)`` first.
    public static func sidebarItem() -> MidgarSidebarItem {
        #if os(iOS)
        let card = MidgarSidebarStanding(title: title) { MidgarBugBoardEntryView(style: .compact, open: $0) }
        #else
        let card = MidgarSidebarStanding(title: title)
        #endif
        return MidgarSidebarItem(id: sidebarID, kind: .standing(card))
    }

    /// Opens the board when `id` is its entry in the sidebar, and tells whether it was.
    @discardableResult
    public static func open(sidebarItem id: String) -> Bool {
        guard id == sidebarID else {
            return false
        }
        open()
        return true
    }

    /// The id of ``sidebarItem()``.
    public nonisolated static let sidebarID = "midgar.board"
}
