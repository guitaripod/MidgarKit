import Foundation
import MidgarBoard

/// Everything a row about a conversation shows.
struct BoardConversationLine: Equatable, Identifiable {
    /// How many conversations the first screen shows before it offers all of them.
    static let shownAtFirst = 5

    let id: UUID
    let opening: String
    let standing: BoardStanding
    let preview: String
    let time: String
    let isUnread: Bool

    var spoken: String {
        BoardVoice.sentences([opening, preview, preview == standing.text ? nil : standing.text, time])
    }

    @MainActor
    static func lines(of model: MidgarBoardModel, now: Date = Date()) -> [BoardConversationLine] {
        model.conversations.map { summary in
            let holdup = model.holdup(of: summary.id)
            let standing = BoardVoice.standing(summary, holdup: holdup, fix: model.fix(in: summary.fixedVersion))
            return BoardConversationLine(
                id: summary.id,
                opening: BoardVoice.opening(summary.opening),
                standing: standing,
                preview: BoardVoice.preview(summary, standing: standing, holdup: holdup),
                time: BoardVoice.shortTime(summary.last?.at ?? summary.updatedAt, now: now),
                isUnread: summary.unread > 0
            )
        }
    }
}

/// Everything a row about a known bug shows.
struct BoardKnownLine: Equatable, Identifiable {
    let id: Int
    let title: String
    let standing: BoardStanding
    let people: Int
    let isMine: Bool
    /// The App Store's page of the version with the fix, when the person has yet to get it there and may be led there.
    let page: URL?
    /// Whether the person can say "me too". It no longer helps once the bug is fixed, and a children's app sends nothing but words.
    let takesMeToo: Bool

    @MainActor
    static func lines(of model: MidgarBoardModel) -> [BoardKnownLine] {
        model.home.known.map { bug in
            let fix = model.fix(in: bug.fixedVersion)
            let page: URL? = if model.leadsOut, bug.status == .fixed, case .onTheStore(_, let page) = fix { page } else { nil }
            return BoardKnownLine(
                id: bug.id,
                title: bug.title,
                standing: BoardVoice.standing(bug, fix: fix),
                people: bug.people,
                isMine: bug.mine,
                page: page,
                takesMeToo: bug.status != .fixed && model.configuration.audience == .everyone
            )
        }
    }
}
