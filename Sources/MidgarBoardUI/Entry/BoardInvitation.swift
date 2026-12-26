import Foundation
import MidgarBoard
import MidgarUI

/// What the way in says right now: that somebody listens, or that an answer waits.
struct BoardInvitation: Equatable {
    let title: String
    /// Under the title where there is room for a line: the beginning of the answer once there is one.
    let detail: String
    /// The same line where the card has half a page's width.
    let brief: String
    /// What a screen reader adds after a while: what the board is for.
    let offer: String?
    /// How many conversations have an answer the person has not seen.
    let unread: Int

    var isAnswer: Bool {
        unread > 0
    }

    @MainActor
    static var now: BoardInvitation {
        invitation(of: MidgarBugBoard.model, wording: MidgarBugBoard.wording)
    }

    @MainActor
    static func invitation(of model: MidgarBoardModel?, wording: MidgarBoardConfiguration.Wording) -> BoardInvitation {
        guard let model, let answered = model.home.threads.first(where: { $0.unread > 0 }) else {
            return BoardInvitation(title: BoardVoice.wayIn(wording), detail: BoardStrings.writeToMe, brief: BoardStrings.writeToMe, offer: BoardStrings.cardOffer, unread: 0)
        }
        let isMarcus = answered.last?.author != .helper
        let words = answered.last.map { BoardMarkup.words(of: $0.text) }.flatMap { $0.allSatisfy(\.isWhitespace) ? nil : $0 }
        return BoardInvitation(
            title: isMarcus ? BoardStrings.marcusAnswered : BoardStrings.helperAnswered,
            detail: BoardVoice.oneLine(words ?? BoardVoice.opening(answered.opening), limit: 90),
            brief: BoardStrings.readAnswer,
            offer: nil,
            unread: model.unread
        )
    }
}

/// The colours of the board's card on a page, a green clearing under the night of the Midgar portal's own.
enum BoardCardPalette {
    static let top = MidgarColor(lightHex: 0x1E6B4C, darkHex: 0x0F3B2B)
    static let bottom = MidgarColor(lightHex: 0x0F4735, darkHex: 0x082219)
}

/// The colours of the rating's card beside it, the last light of the day.
enum BoardRatingPalette {
    static let top = MidgarColor(lightHex: 0x8F5A17, darkHex: 0x4C3110)
    static let bottom = MidgarColor(lightHex: 0x5E350C, darkHex: 0x2A1907)
}

extension MidgarBugBoard {
    /// The board's entry in a ``MidgarSidebar``: the small card on glass, which the sidebar stands at its foot whatever section lists it, with the list going on behind it, and which says by itself when I answered. Give every tap to ``open(sidebarItem:)`` first.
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
