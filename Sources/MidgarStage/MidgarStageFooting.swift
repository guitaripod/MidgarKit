/// Tells when a stage has lost its step with the display, which a single hold-up can do to it for good.
///
/// With glass over the stage the compositor takes two of a 120 Hz display's beats for a picture, and the system then
/// lends the layer a fourth drawable. After a frame that came very late it takes that one back, and with three the
/// display link hands out two frames every three beats: 80 a second, for as long as nothing has Core Animation look
/// at the layer again. ``MidgarStageLoop`` touches the layer whenever this asks for it.
struct MidgarStageFooting: Equatable, Sendable {
    enum Word: Equatable {
        case nothing
        /// The layer is to be touched, for this frame came late and so did others just before it.
        case touch
        /// The frames come on time again, so many seconds after the first touch.
        case back(after: Double)
    }

    /// The latest frames, the last one in the lowest bit, where a set bit is a late one.
    private var recent: UInt8 = 0
    private var last: Double?
    private var touchedAt: Double?
    private var touches = 0
    private var restsUntil = -Double.infinity

    private static let looksBack: UInt8 = 0b11_1111
    private static let lateFramesOfALostStep = 3
    /// A display that stays behind after this many touches cannot keep up for another reason, and is left alone for
    /// ``breather`` seconds.
    private static let mostTouches = 12
    private static let breather = 2.0

    /// Counts a frame the display link dated `timestamp` while it was asked for `rate` frames a second.
    mutating func note(timestamp: Double, rate: Double) -> Word {
        defer { last = timestamp }
        guard let last, rate > 0 else { return .nothing }
        let isLate = timestamp - last > 1.25 / rate
        recent = (recent << 1 | (isLate ? 1 : 0)) & Self.looksBack
        if recent == 0, let touchedAt {
            self.touchedAt = nil
            touches = 0
            return .back(after: timestamp - touchedAt)
        }
        guard isLate, recent.nonzeroBitCount >= Self.lateFramesOfALostStep, timestamp >= restsUntil else { return .nothing }
        touchedAt = touchedAt ?? timestamp
        touches += 1
        if touches == Self.mostTouches {
            touches = 0
            restsUntil = timestamp + Self.breather
        }
        return .touch
    }

    /// Forgets the frames so far, as when the rate asked for changes.
    mutating func restart() {
        recent = 0
        last = nil
        touchedAt = nil
        touches = 0
    }
}
