import Foundation

/// The thresholds that decide when events are sent. ``standard`` is what apps run; tests inject smaller or faster ones.
struct MidgarSignalsPolicy: Sendable {
    static let standard = MidgarSignalsPolicy(
        flushThreshold: 20,
        firstFlushDelay: 10,
        flushInterval: 60,
        minimumSpacing: 10,
        maximumBatchEvents: 50,
        maximumBatchBytes: 32 * 1024,
        maximumQueued: 500,
        defaultRetryAfter: 60,
        maximumRetryAfter: 3_600,
        persistInterval: 5
    )

    /// A flush starts as soon as this many events are queued.
    let flushThreshold: Int
    /// Seconds from the first event of a run to its first flush. Most of what a visit has to say is said by then, and a visit that ends in a crash or in a Mac app's quit is not told when it ends.
    let firstFlushDelay: TimeInterval
    /// Seconds between flushes while events are waiting, and the wait after a request that did not get through, which doubles with each one in a row.
    let flushInterval: TimeInterval
    /// Seconds between two automatic requests.
    let minimumSpacing: TimeInterval
    let maximumBatchEvents: Int
    let maximumBatchBytes: Int
    /// The queue keeps at most this many events, dropping the oldest first.
    let maximumQueued: Int
    /// The wait after a 429 that carried no `Retry-After`.
    let defaultRetryAfter: TimeInterval
    /// The longest wait of either kind: a `Retry-After` above this is shortened to it, and the doubling stops at it.
    let maximumRetryAfter: TimeInterval
    /// Queued events and the uniqueness ledger are written to disk at most this many seconds after they change, and at once on a flush.
    let persistInterval: TimeInterval
    /// How long a story is held before it is queued, drawn at random from this range of seconds: six to forty-eight hours.
    var storyDelay: ClosedRange<TimeInterval> = 21_600...172_800
}
