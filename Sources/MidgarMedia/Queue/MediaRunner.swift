import Foundation

/// What somebody making a picture says while they do.
public enum MediaMaking: Sendable, Equatable {
    /// The picture so far, as the bytes of an image file, which one it is and how many are expected.
    case sketch(Data, index: Int, of: Int)
    /// All of it, by the names the app keeps the results under. It is the last thing said.
    case made([String])
}

/// A reason a picture could not be made, in words for whoever asked for it.
public struct MediaRefusal: Error, Sendable, Equatable {
    public var message: String
    /// Off where asking for the same again would only be refused again.
    public var canRetry: Bool

    public init(_ message: String, canRetry: Bool = true) {
        self.message = message
        self.canRetry = canRetry
    }
}

/// Takes what is asked for and has it made, one after another, whoever it is that makes it.
///
/// It keeps the queue honest and nothing more: it knows no service, no price and no screen. Stopping something cancels
/// the task that makes it, and whatever that task says afterwards is not heard.
@MainActor
public final class MediaRunner {
    public typealias Make = @MainActor (MediaJob) -> AsyncThrowingStream<MediaMaking, any Error>

    public enum Change: Sendable {
        /// Something was asked for, waits, or was put away.
        case queued
        case started(MediaJob)
        case sketched(MediaJob, Data)
        case finished(MediaJob)
        case failed(MediaJob, any Error)
        case stopped(MediaJob)
    }

    public private(set) var queue: MediaQueue
    public var onChange: ((Change) -> Void)?

    private let make: Make
    private var tasks: [String: (turn: Int, task: Task<Void, Never>)] = [:]
    private var turn = 0

    public init(limit: Int = 1, depth: Int = 8, make: @escaping Make) {
        queue = MediaQueue(limit: limit, depth: depth)
        self.make = make
    }

    isolated deinit {
        for entry in tasks.values { entry.task.cancel() }
    }

    /// Takes something in, and says whether there was room for it.
    @discardableResult
    public func ask(_ job: MediaJob) -> Bool {
        guard queue.add(job) else { return false }
        onChange?(.queued)
        startNext()
        return true
    }

    public func stop(_ id: String) {
        guard let job = queue[id], !job.isOver else { return }
        tasks.removeValue(forKey: id)?.task.cancel()
        queue.stop(id)
        if let job = queue[id] { onChange?(.stopped(job)) }
        startNext()
    }

    public func stopAll() {
        for job in queue.open.reversed() { stop(job.id) }
    }

    @discardableResult
    public func retry(_ id: String) -> Bool {
        guard queue.retry(id) else { return false }
        onChange?(.queued)
        startNext()
        return true
    }

    public func putAway(_ id: String) {
        queue.putAway(id)
        onChange?(.queued)
    }

    private func startNext() {
        while let job = queue.start() {
            turn += 1
            let turn = turn
            onChange?(.started(job))
            let making = make(job)
            let task = Task { [weak self] in
                do {
                    for try await said in making { self?.hear(said, of: job.id, turn: turn) }
                    self?.end(job.id, turn: turn, with: MediaRefusal(""))
                } catch {
                    self?.end(job.id, turn: turn, with: error)
                }
            }
            tasks[job.id] = (turn, task)
        }
    }

    /// Whether what is heard comes from the task that is making it now, and not from one that was stopped.
    private func isLive(_ id: String, _ turn: Int) -> Bool { tasks[id]?.turn == turn }

    private func hear(_ said: MediaMaking, of id: String, turn: Int) {
        guard isLive(id, turn) else { return }
        switch said {
        case .sketch(let bytes, let index, let count):
            queue.sketched(id, index, of: count)
            if let job = queue[id] { onChange?(.sketched(job, bytes)) }
        case .made(let results):
            tasks[id] = nil
            queue.finish(id, results: results)
            if let job = queue[id] { onChange?(.finished(job)) }
            startNext()
        }
    }

    private func end(_ id: String, turn: Int, with error: any Error) {
        guard isLive(id, turn) else { return }
        tasks[id] = nil
        let refusal = error as? MediaRefusal
        queue.fail(id, refusal?.message ?? error.localizedDescription, canRetry: refusal?.canRetry ?? true)
        if let job = queue[id] { onChange?(.failed(job, error)) }
        startNext()
    }
}
