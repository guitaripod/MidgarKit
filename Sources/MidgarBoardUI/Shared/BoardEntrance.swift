import Foundation
import MidgarBoard

/// How the person came to the board and what they brought along.
struct BoardEntrance {
    var door = MidgarBoardDoor.settings
    /// The fingerprint of the crash they came from.
    var crash: String?
    /// The screenshot they want to show.
    var picture: Data?
    /// Words the app has ready for them, which they can change before they send them.
    var words: String?

    /// Whether they came to write something, so the keyboard may be up at once.
    var isInAHurry: Bool {
        guard words == nil else {
            return true
        }
        return switch door {
        case .screenshot, .crash, .shortcut: true
        default: false
        }
    }

    /// What the person left in the field the last time, with what the app brings under it unless it is there already.
    func joined(to draft: MidgarBoardDraft) -> MidgarBoardDraft {
        guard let words, !draft.text.contains(words) else {
            return draft
        }
        var joined = draft
        joined.text = draft.text.isEmpty ? words : "\(draft.text)\n\n\(words)"
        return joined
    }
}
