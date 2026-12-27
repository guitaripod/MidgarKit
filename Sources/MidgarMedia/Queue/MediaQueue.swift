import Foundation

/// One thing somebody asked for, from the press until it is put away.
public struct MediaJob: Sendable, Equatable, Identifiable {
    public enum State: Sendable, Equatable {
        case waiting
        case working
        case done
        /// `canRetry` is off where asking again would only be refused again.
        case failed(String, canRetry: Bool)
        case stopped
    }

    public let id: String
    public var words: String
    public var recipe: MediaRecipe
    /// The pictures it starts from, by whatever name the app keeps them under.
    public var references: [String]
    /// Height over width of what will come out.
    public var ratio: Double
    public var asked: Date
    public private(set) var state = State.waiting
    public private(set) var began: Date?
    /// How many sketches have come, and how many are expected.
    public private(set) var step = 0
    public private(set) var steps = 0
    /// What it made, by the app's names for them.
    public private(set) var results: [String] = []

    public init(
        id: String = UUID().uuidString, words: String, recipe: MediaRecipe, references: [String] = [], ratio: Double = 1,
        asked: Date = Date()
    ) {
        self.id = id
        self.words = words
        self.recipe = recipe
        self.references = references
        self.ratio = ratio
        self.asked = asked
    }

    public var isOver: Bool {
        switch state {
        case .waiting, .working: false
        case .done, .failed, .stopped: true
        }
    }

    /// How far it is, once something of it has been seen.
    public var progress: Double? {
        guard step > 0 else { return nil }
        return Double(step) / Double(max(steps, step) + 1)
    }

    fileprivate mutating func begin(at now: Date) {
        state = .working
        began = now
        step = 0
        steps = 0
    }

    fileprivate mutating func sketched(_ index: Int, of count: Int) {
        step = max(step, index + 1)
        steps = max(steps, count)
    }

    fileprivate mutating func end(_ next: State, results made: [String] = []) {
        state = next
        results = made
    }

    fileprivate mutating func again(at now: Date) {
        state = .waiting
        asked = now
        began = nil
        step = 0
        results = []
    }
}

/// What has been asked for and not yet put away, oldest first. It is a value: whoever owns it says what happened and
/// asks what to start, and nothing here waits, draws or talks to anybody.
public struct MediaQueue: Sendable, Equatable {
    /// How many are made at once. A service that does one a person at a time answers a second with a refusal.
    public var limit: Int
    /// How many may wait, so a finger left on a button does not spend everything there is.
    public var depth: Int
    public private(set) var jobs: [MediaJob] = []
    private var away: (job: MediaJob, index: Int)?

    public init(limit: Int = 1, depth: Int = 8) {
        self.limit = max(1, limit)
        self.depth = max(1, depth)
    }

    public static func == (one: MediaQueue, other: MediaQueue) -> Bool {
        one.jobs == other.jobs && one.limit == other.limit && one.away?.job == other.away?.job
    }

    public subscript(id: String) -> MediaJob? { jobs.first { $0.id == id } }

    public var working: [MediaJob] { jobs.filter { $0.state == .working } }
    public var waiting: [MediaJob] { jobs.filter { $0.state == .waiting } }
    /// Everything that will still cost something if nobody stops it.
    public var open: [MediaJob] { jobs.filter { !$0.isOver } }
    public var hasRoom: Bool { waiting.count < depth }

    /// Takes something in, and says whether there was room for it.
    @discardableResult
    public mutating func add(_ job: MediaJob) -> Bool {
        guard hasRoom, self[job.id] == nil else { return false }
        jobs.append(job)
        return true
    }

    /// The next to start, marked as started, or nil while there is nothing to start or no hand free for it.
    public mutating func start(at now: Date = Date()) -> MediaJob? {
        guard working.count < limit, let index = jobs.firstIndex(where: { $0.state == .waiting }) else { return nil }
        jobs[index].begin(at: now)
        return jobs[index]
    }

    public mutating func sketched(_ id: String, _ index: Int, of count: Int) {
        change(id, from: [.working]) { $0.sketched(index, of: count) }
    }

    public mutating func finish(_ id: String, results: [String]) {
        change(id, from: [.working]) { $0.end(.done, results: results) }
    }

    public mutating func fail(_ id: String, _ reason: String, canRetry: Bool = true) {
        change(id, from: [.working, .waiting]) { $0.end(.failed(reason, canRetry: canRetry)) }
    }

    public mutating func stop(_ id: String) {
        change(id, from: [.working, .waiting]) { $0.end(.stopped) }
    }

    /// Asks for the same again. It goes to the back, behind what was asked for since.
    @discardableResult
    public mutating func retry(_ id: String, at now: Date = Date()) -> Bool {
        guard hasRoom, let index = jobs.firstIndex(where: { $0.id == id }) else { return false }
        switch jobs[index].state {
        case .stopped, .failed(_, canRetry: true): break
        case .waiting, .working, .done, .failed: return false
        }
        var job = jobs.remove(at: index)
        job.again(at: now)
        jobs.append(job)
        return true
    }

    /// Takes something that is over off the queue. It can be brought back until the next one is.
    public mutating func putAway(_ id: String) {
        guard let index = jobs.firstIndex(where: { $0.id == id }), jobs[index].isOver else { return }
        away = (jobs.remove(at: index), index)
    }

    public var canBringBack: Bool { away != nil }

    @discardableResult
    public mutating func bringBack() -> MediaJob? {
        guard let kept = away else { return nil }
        away = nil
        jobs.insert(kept.job, at: min(kept.index, jobs.count))
        return kept.job
    }

    private mutating func change(_ id: String, from states: [MediaJob.State], _ body: (inout MediaJob) -> Void) {
        guard let index = jobs.firstIndex(where: { $0.id == id }), states.contains(jobs[index].state) else { return }
        body(&jobs[index])
    }
}
