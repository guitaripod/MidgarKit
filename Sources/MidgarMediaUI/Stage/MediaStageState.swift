#if os(iOS)
import UIKit

/// Everything a stage is told, in one value, so it is handed a state rather than asked to reach back for one.
public struct MediaStageState {
    public enum Face: Equatable, Sendable {
        /// Nothing has been asked for.
        case empty
        /// Something has, and there is nothing of it to see yet.
        case waiting
        /// The picture so far is here.
        case painting
        case finished
        case failed
        case stopped
    }

    public var face: Face = .empty
    /// What is happening, or what stopped it.
    public var sentence: String?
    /// Under that line while there is nothing to see yet: that nobody has to stay and watch.
    public var note: String?
    /// The render being watched, which gives the opening its character. Nil for a wait that is no render's.
    public var render: String?
    /// How far it is, 0...1, or nil while nobody can say.
    public var progress: Double?
    /// The step its picture is at.
    public var step = 0
    /// It takes minutes or hours, and `sketch` is a picture of the work: it is shown plainly, and calmly enough to be left
    /// open all that time.
    public var isLong = false
    /// How many other renders are out besides it.
    public var others = 0
    /// All of it is made and the last of it is on its way here.
    public var isRipening = false
    /// The finished thing just came out of the render that was being watched: it breaks through.
    public var arrival: String?
    /// What stands on the stage, so its better pixels are told apart from another picture.
    public var subject: String?
    /// The picture held on the stage: a finished one, or the one a failure stands over.
    public var picture: UIImage?
    /// What the picture was made from. It is seen for as long as a finger rests on the picture.
    public var before: UIImage?
    /// The picture so far.
    public var sketch: UIImage?
    /// A picture whose colours light an otherwise empty stage.
    public var light: CGImage?
    /// Height over width of what will come out, decided before it starts.
    public var ratio: CGFloat = 1
    /// The words that made it and what is known about it.
    public var caption: String?
    public var facts: String?
    public var emptyTitle: String?
    public var emptyBody: String?
    /// What can be done about the state it is in, the one worth a press without reading the rest first.
    public var remedies: [String] = []
    /// The words are written and nothing is made yet: the opening has the shape the render will have.
    public var isFramed = false
    public var spoken: String?
    public var isOpenable = false
    /// A clip is playing in the stage's `overlay`.
    public var overlayVisible = false
    /// How far the picture under the words is let go of.
    public var dim: CGFloat = 0

    public init(face: Face = .empty) { self.face = face }

    /// Whether something stands on the stage that a hand can take hold of.
    public var holdsPicture: Bool {
        (picture != nil || overlayVisible) && (face == .finished || face == .failed || face == .stopped)
    }

    /// Whether a render is out and this is it.
    public var isWorking: Bool { render != nil && (face == .waiting || face == .painting) }
}
#endif
