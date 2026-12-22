import Foundation
import MidgarBoard

/// How the person came to the board and what they brought along.
struct BoardEntrance {
    var door = MidgarBoardDoor.settings
    /// The fingerprint of the crash they came from.
    var crash: String?
    /// The screenshot they want to show.
    var picture: Data?

    /// Whether they came to write something, so the keyboard may be up at once.
    var isInAHurry: Bool {
        switch door {
        case .screenshot, .crash, .shortcut: true
        default: false
        }
    }
}
