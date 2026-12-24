import Foundation
import MidgarBoard

/// What the board's Home Screen quick action says. The system draws every icon there in one colour, a contact's picture included, so the colour comes from an emoji, which it leaves alone.
struct BoardQuickAction: Equatable {
    let title: String
    let subtitle: String

    /// An invitation to write.
    static func invitation(_ wording: MidgarBoardConfiguration.Wording) -> BoardQuickAction {
        BoardQuickAction(title: BoardVoice.wayIn(wording).ending(in: emoji(wording)), subtitle: BoardVoice.title(wording))
    }

    /// The news that a conversation has an answer the person has not seen. It never quotes one, since anybody who holds the phone can read it.
    static func answer(in summary: MidgarBoardSummary, _ wording: MidgarBoardConfiguration.Wording) -> BoardQuickAction {
        let (news, emoji) = switch (summary.last?.author, summary.status) {
        case (.marcus, _): (BoardStrings.marcusAnswered, "💌")
        case (_, .fixed): (BoardStrings.statusFixed, "🎉")
        default: (BoardStrings.helperAnswered, "💌")
        }
        return BoardQuickAction(title: news.ending(in: emoji), subtitle: BoardVoice.wayIn(wording))
    }

    private static func emoji(_ wording: MidgarBoardConfiguration.Wording) -> String {
        switch wording {
        case .bug: "🐞"
        case .problem: "🛟"
        }
    }
}

private extension String {
    /// Puts an emoji behind the text and keeps it on the line of the last word, so that a title too long for the menu never leaves the emoji on a line by itself.
    func ending(in emoji: String) -> String {
        "\(self)\u{A0}\(emoji)"
    }
}
