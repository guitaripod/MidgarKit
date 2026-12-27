#if os(iOS)
import Foundation
import MidgarMedia
import UIKit

extension MediaStageState {
    /// A job as a stage shows it while it waits or is made. `note` says what whoever is waiting may do meanwhile. The
    /// frame has the shape that was asked for until a sketch shows the one the picture really takes.
    public init(job: MediaJob, sketch: UIImage? = nil, others: Int = 0, note: String? = nil, now: Date = Date()) {
        self.init(face: sketch == nil ? .waiting : .painting)
        render = job.id
        ratio = sketch.flatMap(Self.ratio(of:)) ?? CGFloat(job.ratio)
        caption = job.words
        self.others = others
        self.sketch = sketch
        self.note = note
        step = job.step
        progress = job.progress
        guard let began = job.began else {
            sentence = MediaWords.waitsItsTurn
            return
        }
        let elapsed = max(0, Int(now.timeIntervalSince(began)))
        spoken = [sketch == nil ? MediaWords.setsOut : MediaWords.takesShape, job.words].joined(separator: ", ")
        guard elapsed > 0 else {
            sentence = sketch == nil ? MediaWords.setsOut : MediaWords.takesShape
            return
        }
        let seconds = Duration.seconds(elapsed).formatted(.units(allowed: [.minutes, .seconds], width: .narrow))
        sentence = sketch == nil ? MediaWords.setsOut(seconds) : MediaWords.takesShape(seconds)
    }

    private static func ratio(of picture: UIImage) -> CGFloat? {
        picture.size.width > 0 && picture.size.height > 0 ? picture.size.height / picture.size.width : nil
    }
}

extension MediaShelfItem {
    /// A job as a tile, until its results take its place.
    public init(job: MediaJob) {
        let state: State
        switch job.state {
        case .waiting: state = .waiting
        case .working: state = .working(job.progress)
        case .done: state = .done
        case .failed: state = .failed
        case .stopped: state = .stopped
        }
        self.init(id: job.id, state: state, words: job.words)
    }
}
#endif
