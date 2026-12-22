import Foundation

/// How much of a conversation is on its page: the newest items, and one older one after the other as the person goes up. A conversation of two hundred messages then opens, grows and closes as quickly as one of ten.
struct BoardReach {
    /// How many items a page opens with. A page with room for more asks for them.
    static let opening = 8
    /// How many a page may hold, more than the largest screen keeps ready.
    static let most = 120
    /// How many stay when it holds more than that and the person is at its end, enough to fill the largest screen.
    static let rest = 40

    private(set) var items: [BoardItem] = []
    private var start = 0

    /// The items on the page, from top to bottom.
    var shown: ArraySlice<BoardItem> {
        items[start...]
    }

    /// Whether the conversation has older items than the ones on the page.
    var hasOlder: Bool {
        start > 0
    }

    /// Whether the page holds so much of the past that it should let go of it once the person is at its end.
    var isTooLong: Bool {
        shown.count > Self.most
    }

    /// Takes in how the conversation is now. What is on the page stays on it.
    mutating func take(_ new: [BoardItem]) {
        let oldest = shown.first.flatMap { first in new.firstIndex { $0.id == first.id } }
        start = oldest ?? max(0, new.count - Self.opening)
        items = new
    }

    /// Lets go of the older items the person went back for.
    mutating func letGo() {
        start = max(start, items.count - Self.rest)
    }

    /// Goes back by one item and hands it over, if there is an older one.
    mutating func goBack() -> BoardItem? {
        guard hasOlder else {
            return nil
        }
        start -= 1
        return items[start]
    }
}
