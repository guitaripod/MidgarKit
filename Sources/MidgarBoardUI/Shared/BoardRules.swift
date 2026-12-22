import Foundation
import MidgarBoard

/// Whether a message takes more pictures, and how many.
enum BoardRoom: Equatable {
    case takes(Int)
    /// It takes none, for the reason given.
    case full(String)
}

/// What every platform decides in the same way.
extension MidgarBoardModel {
    /// How many more pictures the message being written takes. The ones that are still being read count as well.
    func room(in draft: MidgarBoardDraft, arriving: Int, conversation: UUID?) -> BoardRoom {
        let has = draft.pictures.count + arriving
        guard has < Self.maximumPictures else {
            return .full(BoardStrings.fourPicturesAtMost)
        }
        let room = (1...(Self.maximumPictures - has)).last { hasRoom(for: has + $0, in: conversation) }
        return room.map(BoardRoom.takes) ?? .full(BoardStrings.noRoomForPictures)
    }

    /// Whether the board may lead out of the app, to a web page or the App Store. A Kids app's never does.
    var leadsOut: Bool {
        configuration.audience == .everyone
    }

    /// Whether the helper is offered or was answered about, so that its switch belongs in the menu.
    var offersHelper: Bool {
        configuration.audience == .everyone && (helper == .on || helper == .off || helper == .unasked)
    }
}

extension MidgarBoardDraft {
    /// The draft of someone who comes to say what they were doing when the app crashed. Words of an earlier visit stay as they are.
    func about(_ crash: String) -> MidgarBoardDraft {
        var draft = self
        draft.starter = isEmpty ? .crash : starter
        draft.crash = crash
        return draft
    }

    /// The draft as it is sent. Someone who only chose how to begin has said enough: that becomes the words.
    var worded: MidgarBoardDraft {
        guard pictures.isEmpty, text.allSatisfy(\.isWhitespace), let starter else {
            return self
        }
        var letter = self
        letter.text = BoardVoice.title(starter)
        return letter
    }
}

extension MidgarBoardConversation {
    /// Whether nothing more can be written here, because the conversation is full, the person was shut out, or the board refused the message it was to begin with.
    var isClosedToWords: Bool {
        rows.contains { row in
            guard case .bubble(let bubble) = row.content, case .refused(let refusal) = bubble.delivery else {
                return false
            }
            return refusal == .full || refusal == .blocked || row.id == .written(id)
        }
    }
}
