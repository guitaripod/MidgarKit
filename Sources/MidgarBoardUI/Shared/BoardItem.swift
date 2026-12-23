import Foundation
import MidgarBoard

/// Where a message stands in a run of messages by the same person: the first carries the name, the last the time.
struct BoardPlace: Equatable {
    var isFirst = true
    var isLast = true
}

/// What a conversation shows from top to bottom: its rows, and the day over the first message of each day. Every platform draws the same items.
struct BoardItem: Equatable, Identifiable {
    enum ID: Hashable {
        /// A day, and how often it was named before: a message that waits since Monday stands under the answers of Tuesday.
        case day(Date, Int)
        case row(MidgarBoardRow.ID)
    }

    enum Content: Equatable {
        case day(String)
        case bubble(MidgarBoardBubble, BoardPlace)
        case notice(MidgarBoardNotice, at: Date)
        case consent
        case writing
        case marcusWriting
        /// Everything below came since the person last looked.
        case unseen
        case choices([String])
        case verdict
    }

    /// How far an item is from the one above it.
    enum Gap: Equatable {
        /// The next message of the same run.
        case run
        case row
        case day
    }

    /// Messages of the same person that follow each other this closely are one run.
    static let breath: TimeInterval = 600

    let id: ID
    let content: Content
    let gap: Gap

    /// Whether it only names the day of what is under it.
    var isDay: Bool {
        if case .day = content { true } else { false }
    }

    /// The number of the message on the board.
    var seq: Int? {
        if case .bubble(let bubble, _) = content { bubble.seq } else { nil }
    }

    /// Whether somebody other than the person wrote it.
    var isAnswer: Bool {
        if case .bubble(let bubble, _) = content { bubble.author != .person } else { false }
    }

    static func items(for rows: [MidgarBoardRow], now: Date = Date(), calendar: Calendar = .current) -> [BoardItem] {
        var items: [BoardItem] = []
        var days = BoardDays(calendar)
        var day: Date?
        var named: [Date: Int] = [:]
        for (index, row) in rows.enumerated() {
            if let date = row.date ?? (row.id == .unseen ? rows.dropFirst(index + 1).first?.date : nil), case let start = days.start(of: date), start != day {
                if day != nil || !calendar.isDate(date, inSameDayAs: now) {
                    items.append(BoardItem(id: .day(start, named[start, default: 0]), content: .day(BoardVoice.day(date)), gap: .day))
                    named[start, default: 0] += 1
                }
                day = start
            }
            let place = BoardPlace(
                isFirst: index == 0 || !row.continues(rows[index - 1], calendar: calendar),
                isLast: index == rows.count - 1 || !rows[index + 1].continues(row, calendar: calendar)
            )
            items.append(BoardItem(id: .row(row.id), content: content(of: row, at: place), gap: place.isFirst ? .row : .run))
        }
        return items
    }

    private static func content(of row: MidgarBoardRow, at place: BoardPlace) -> Content {
        switch row.content {
        case .bubble(let bubble): .bubble(bubble, place)
        case .notice(let notice, let date): .notice(notice, at: date)
        case .consent: .consent
        case .writing: .writing
        case .marcusWriting: .marcusWriting
        case .unseen: .unseen
        case .choices(let choices): .choices(choices)
        case .verdict: .verdict
        }
    }

    /// What a screen reader says once the conversation went from `old` to `new`: everything that came, what holds up the person's own words from now on, and what Marcus put on them.
    static func news(in new: [BoardItem], since old: [BoardItem]) -> String {
        let before = Dictionary(old.map { ($0.id, $0) }) { first, _ in first }
        return BoardVoice.sentences(new.map { item in
            guard let known = before[item.id] else {
                return item.announcement
            }
            return BoardVoice.sentences([item.holdup == known.holdup ? nil : item.holdup, item.reaction == known.reaction ? nil : item.reaction])
        })
    }

    /// What a screen reader says when the item arrives. Of the person's own words that is only what holds them up, since they know the rest.
    private var announcement: String? {
        switch content {
        case .bubble(let bubble, _): bubble.author == .person ? holdup : BoardVoice.spoken(bubble)
        case .notice(let notice, _): BoardVoice.text(notice)
        case .consent: BoardStrings.wantAnAnswer
        case .writing: BoardStrings.readingYourWords
        case .marcusWriting: BoardStrings.marcusIsWriting
        case .choices(let choices): BoardVoice.sentences(choices)
        case .verdict: BoardStrings.isItGone
        case .day, .unseen: nil
        }
    }

    private var reaction: String? {
        if case .bubble(let bubble, _) = content { bubble.his.map { BoardStrings.marcusReacted($0.emoji) } } else { nil }
    }

    private var holdup: String? {
        if case .bubble(let bubble, _) = content { BoardVoice.holdup(bubble.delivery) } else { nil }
    }
}

/// Tells when the day of a date began. Messages follow each other, so it asks the calendar, which is slow, only about the first one of each day.
private struct BoardDays {
    private let calendar: Calendar
    private var day: Range<Date>?

    init(_ calendar: Calendar) {
        self.calendar = calendar
    }

    mutating func start(of date: Date) -> Date {
        if let day, day.contains(date) {
            return day.lowerBound
        }
        guard let found = calendar.dateInterval(of: .day, for: date) else {
            return calendar.startOfDay(for: date)
        }
        day = found.start..<found.end
        return found.start
    }
}

private extension MidgarBoardRow {
    var date: Date? {
        switch content {
        case .bubble(let bubble): bubble.at
        case .notice(_, let date): date
        case .consent, .writing, .marcusWriting, .unseen, .choices, .verdict: nil
        }
    }

    /// Whether this row goes on right after `other`, said by the same person on the same day.
    func continues(_ other: MidgarBoardRow, calendar: Calendar) -> Bool {
        guard case .bubble(let mine) = content, case .bubble(let theirs) = other.content else {
            return false
        }
        return mine.author == theirs.author && mine.at.timeIntervalSince(theirs.at) < BoardItem.breath && calendar.isDate(mine.at, inSameDayAs: theirs.at)
    }
}
