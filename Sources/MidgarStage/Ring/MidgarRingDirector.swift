import Foundation

/// Everything one picture of a ring is made from.
struct MidgarRingFrame: Sendable, Equatable {
    /// How far round the light is, from 0 up to but not including 1. The end of a lap looks like its beginning.
    var phase: Double
    /// How many strands are wound, with a fraction while one joins.
    var strands: Double
    /// How brightly the ring answers something that just happened.
    var beat: Double
    /// From 0, nothing, to 1, there.
    var fade: Double
    var palette: [SIMD4<Float>]
}

/// Moves a ring through time: the light goes round by itself, a finger can turn it and let it run on, strands join without a jump, and it swells when something good happens. It draws nothing and knows no clock but the one it is handed.
struct MidgarRingDirector: Sendable, Equatable {
    /// How a ring is used.
    enum Role: Sendable {
        /// The picture of a page: at the display's rate while anyone may be looking closely.
        case page
        /// Behind something else, such as the foot of a sidebar: slow and frugal.
        case ambient
    }

    static let lap = 8.0
    static let ambientLap = 20.0
    static let joining = 1.8
    static let recolouring = 0.6
    static let entrance = 0.9
    /// How long a page's ring runs at the display's rate after the last thing that happened.
    static let attention = 60.0
    /// The moment of the lap a still ring shows: the light at the front.
    static let stillPhase = 0.19
    /// The share of its speed a turned ring keeps each second after the finger let go.
    private static let glide = 0.22
    private static let fastest = 2.5
    private static let beatAt = 0.25
    private static let beatWidth = 0.42

    let role: Role
    private(set) var now = 0.0
    private(set) var phase = MidgarRingDirector.stillPhase
    /// Laps a second on top of its own pace, from a finger.
    private(set) var spin = 0.0
    private(set) var isHeld = false
    private var isStill: Bool
    private var look: MidgarRingLook
    private var before: MidgarRingLook
    private var changedAt: Double?
    private var strandsBefore: Double
    private var beats: [Double] = []
    private var bornAt: Double?
    private var touchedAt = 0.0

    init(_ look: MidgarRingLook, role: Role = .page, isStill: Bool = false) {
        self.role = role
        self.look = look
        self.isStill = isStill
        before = look
        strandsBefore = look.strands
    }

    /// Moves everything on to `time`. A clock that steps back or stood still for long moves nothing, so a ring that comes back carries on where it was.
    mutating func move(to time: Double) {
        let step = min(max(time - now, 0), 0.1)
        now = time
        bornAt = bornAt ?? time
        guard !isStill else {
            return
        }
        let pace = isHeld ? 0 : 1 / (role == .page ? Self.lap : Self.ambientLap)
        phase = Self.wrapped(phase + step * (pace + (isHeld ? 0 : spin)))
        spin = abs(spin) < 0.001 ? 0 : spin * pow(Self.glide, step)
        beats.removeAll { time - $0 > 2 }
    }

    /// Shows another ring. New strands wind themselves in, and colours that change cross over.
    mutating func show(_ next: MidgarRingLook) {
        guard next != look else {
            return
        }
        strandsBefore = strands
        before = look
        look = next
        changedAt = now
        touch()
    }

    /// Swells once, as when a pass sets out.
    mutating func pulse() {
        guard !isStill else {
            return
        }
        beats.append(now + Self.beatAt)
        touch()
    }

    /// A finger turns the ring by a share of a lap.
    mutating func turn(by laps: Double) {
        isHeld = true
        spin = 0
        phase = Self.wrapped(phase + laps)
        touch()
    }

    /// The finger let go while the ring moved at `speed` laps a second.
    mutating func release(at speed: Double) {
        isHeld = false
        spin = isStill ? 0 : min(max(speed, -Self.fastest), Self.fastest)
        touch()
    }

    mutating func setStill(_ still: Bool) {
        guard still != isStill else {
            return
        }
        isStill = still
        if still {
            phase = Self.stillPhase
            spin = 0
            beats = []
        }
        touch()
    }

    private mutating func touch() {
        touchedAt = now
    }

    private var strands: Double {
        let settled = look.strands + (look.hasRoom && look.strands < Double(MidgarRingLook.mostStrands) ? room : 0)
        guard let changedAt, !isStill else {
            return settled
        }
        return strandsBefore + (settled - strandsBefore) * Self.eased((now - changedAt) / Self.joining)
    }

    /// The strand that waits for a friend breathes a little, once a lap.
    private var room: Double {
        isStill ? 0.42 : 0.42 + 0.1 * sin(2 * .pi * phase)
    }

    var frame: MidgarRingFrame {
        let share = changedAt.map { isStill ? 1 : Float(Self.eased((now - $0) / Self.recolouring)) } ?? 1
        let beat = beats.reduce(0) { $0 + exp(-pow((now - $1) / Self.beatWidth, 2)) }
        return MidgarRingFrame(
            phase: phase,
            strands: strands,
            beat: beat,
            fade: isStill ? 1 : Self.eased((now - (bornAt ?? now)) / Self.entrance),
            palette: zip(before.palette, look.palette).map { $0 + ($1 - $0) * share }
        )
    }

    /// Whether anything happens faster than the ring's own turning.
    private var isBusy: Bool {
        isHeld || spin != 0 || !beats.isEmpty || now - (bornAt ?? now) < Self.entrance || changedAt.map { now - $0 < Self.joining } ?? false
    }

    var pace: MidgarStagePace {
        if isBusy { return .full }
        if role == .ambient { return .rest }
        return now - touchedAt < Self.attention ? .full : .calm
    }

    private static func wrapped(_ phase: Double) -> Double {
        phase - phase.rounded(.down)
    }

    private static func eased(_ share: Double) -> Double {
        let x = min(max(share, 0), 1)
        return x * x * x * (x * (x * 6 - 15) + 10)
    }
}
