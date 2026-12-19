import Foundation

/// Where one card hangs in a frame. The stage is 2 units tall with its centre at the origin, x to the right, y up
/// and z toward the viewer; angles are in radians.
public struct MidgarHeroPose: Sendable, Equatable {
    /// Which of the stage's cards this is. A wall can hang the same card more than once.
    public var card: Int
    public var x: Double
    public var y: Double
    public var z: Double
    public var yaw: Double
    public var pitch: Double
    public var roll: Double
    /// The card's height in stage units.
    public var height: Double
    public var opacity: Double
    /// How far out of focus the card is, from 0, sharp, to 1.
    public var blur: Double
    /// How much of its light the card has lost, from 0 to 1.
    public var dim: Double
    /// Where the band of gloss crosses the card, from 0 at its leading edge to 1 at its trailing one. Outside that
    /// range the band is off the card.
    public var gloss: Double

    public init(
        card: Int, x: Double = 0, y: Double = 0, z: Double = 0, yaw: Double = 0, pitch: Double = 0, roll: Double = 0,
        height: Double, opacity: Double = 1, blur: Double = 0, dim: Double = 0, gloss: Double = MidgarHeroPose.noGloss
    ) {
        self.card = card
        self.x = x
        self.y = y
        self.z = z
        self.yaw = yaw
        self.pitch = pitch
        self.roll = roll
        self.height = height
        self.opacity = opacity
        self.blur = blur
        self.dim = dim
        self.gloss = gloss
    }

    public static let noGloss = -1.0
}

/// A turn of a fanned hand asked for from outside, such as a tap on the line that names the card in front: where
/// the hand was, the card it goes to, and when. The hand flies there, rests as long as it rests on any card, and
/// then moves along by itself again.
public struct MidgarHeroTurn: Sendable, Equatable {
    /// How far the hand had moved along when the turn was asked for, in cards.
    public var from: Double
    /// Where it goes: a whole number of cards along.
    public var to: Double
    /// When the turn was asked for, on the stage's clock.
    public var at: Double

    public init(from: Double, to: Double, at: Double) {
        self.from = from
        self.to = to
        self.at = at
    }
}

/// What a hero stage is told from outside at one moment: its clock, its cards, and what just happened around it.
public struct MidgarHeroMoment: Sendable, Equatable {
    /// Seconds since the stage's first frame.
    public var time: Double
    /// Each card's width over its height, in the order the cards were handed over.
    public var cardShapes: [Double]
    /// When the cards arrived, on the stage's clock.
    public var cardsShownAt: Double?
    /// When the stage was last asked to pulse, such as when a plan was chosen.
    public var pulsedAt: Double?
    /// When the stage was asked to celebrate a purchase.
    public var celebratedAt: Double?
    /// How the device leans, each axis from -1 to 1.
    public var tiltX: Double
    public var tiltY: Double
    /// When the lean last changed enough to see.
    public var tiltMovedAt: Double?
    /// How lively the light is, from 0 to 1, such as the level of the music that plays.
    public var energy: Double
    /// The bands of the music that plays, from the lows up, each from 0 to 1, for a light that draws them.
    public var spectrum: [Float]
    /// Whether nothing may move, as under Reduce Motion: the stage shows its settled picture.
    public var isStill: Bool
    /// Whether the stage should spend as little as it can, as in Low Power Mode.
    public var savesPower: Bool
    /// The last turn of a fanned hand that was asked for from outside.
    public var turn: MidgarHeroTurn?

    public init(
        time: Double, cardShapes: [Double] = [], cardsShownAt: Double? = nil, pulsedAt: Double? = nil,
        celebratedAt: Double? = nil, tiltX: Double = 0, tiltY: Double = 0, tiltMovedAt: Double? = nil,
        energy: Double = 0, spectrum: [Float] = [], isStill: Bool = false, savesPower: Bool = false, turn: MidgarHeroTurn? = nil
    ) {
        self.time = time
        self.cardShapes = cardShapes
        self.cardsShownAt = cardsShownAt
        self.pulsedAt = pulsedAt
        self.celebratedAt = celebratedAt
        self.tiltX = tiltX
        self.tiltY = tiltY
        self.tiltMovedAt = tiltMovedAt
        self.energy = energy
        self.spectrum = spectrum
        self.isStill = isStill
        self.savesPower = savesPower
        self.turn = turn
    }
}

/// Everything the renderer needs for one frame of a hero, worked out from the look and the moment alone, so the
/// same moment always gives the same picture.
public struct MidgarHeroFrame: Sendable, Equatable {
    /// The cards, farthest first.
    public var poses: [MidgarHeroPose]
    /// A turn every card shares, such as a wall's lean and the device's tilt.
    public var groupYaw: Double
    public var groupPitch: Double
    public var groupRoll: Double
    /// The middle of the light, and half the size of the card it pours out from behind. Zero halves leave a plain
    /// glow.
    public var focusX: Double
    public var focusY: Double
    public var focusHalfWidth: Double
    public var focusHalfHeight: Double
    /// The card that hangs in front, as its place among the cards handed over. Nil while no card hangs and where
    /// no one card is in front, as on a wall.
    public var front: Int?
    /// How far the whole stage has faded in, from 0 to 1.
    public var fade: Double
    /// Seconds since the pulse began, while it lasts.
    public var pulseAge: Double?
    /// Seconds since the celebration began, while it lasts.
    public var celebrateAge: Double?
    /// The clock the light and the motes are drawn at.
    public var lightTime: Double
    /// The music's bands the light draws, from the lows up. Empty where nothing may move.
    public var spectrum: [Float]
    public var pace: MidgarStagePace
}

/// Works out each frame of a hero: where the cards hang, where the light sits and how fast the display has to
/// show it.
public enum MidgarHeroDirector {
    static let fadeIn = 0.45
    static let entrance = 1.1
    static let pulseLength = 0.9
    static let celebrationLength = 2.2
    static let tiltLinger = 0.4
    /// The energy below which the light counts as quiet and a stage with nothing else moving may rest.
    static let quietEnergy = 0.01
    /// The clock a still stage is drawn at: a moment in which the light has taken shape.
    static let stillTime = 6.0

    public static func frame(look: MidgarHeroLook, moment: MidgarHeroMoment, aspect: Double) -> MidgarHeroFrame {
        let time = moment.isStill ? stillTime : moment.time
        let shapes = Array(moment.cardShapes.prefix(MidgarHeroLook.mostCards))
        let entered = moment.isStill ? Double.infinity : moment.cardsShownAt.map { max(moment.time - $0, 0) }
        var hanging = Hanging(poses: [], focus: (0, 0, 0, 0), group: (0, 0, 0), moves: false, front: nil)
        if let entered, !shapes.isEmpty {
            let hand = fanHand(at: time, turn: moment.turn, isStill: moment.isStill)
            hanging = hang(shapes, look: look, time: time, hand: hand, entered: entered, aspect: aspect)
        }
        let pulseAge = age(since: moment.pulsedAt, at: moment.time, lasting: pulseLength, isStill: moment.isStill)
        let celebrateAge = age(since: moment.celebratedAt, at: moment.time, lasting: celebrationLength, isStill: moment.isStill)
        breathe(&hanging.poses, pulseAge: pulseAge, celebrateAge: celebrateAge)
        let tilting = moment.tiltMovedAt.map { moment.time - $0 < tiltLinger } ?? false
        let entering = entered.map { $0 < entrance + 0.4 } ?? false
        let lean = moment.isStill ? (0.0, 0.0) : (moment.tiltX, moment.tiltY)
        return MidgarHeroFrame(
            poses: hanging.poses.sorted { $0.z < $1.z },
            groupYaw: hanging.group.0 + lean.0 * 0.16,
            groupPitch: hanging.group.1 - lean.1 * 0.12,
            groupRoll: hanging.group.2,
            focusX: hanging.focus.0,
            focusY: hanging.focus.1,
            focusHalfWidth: hanging.focus.2,
            focusHalfHeight: hanging.focus.3,
            front: hanging.front,
            fade: moment.isStill ? 1 : smooth(moment.time / fadeIn),
            pulseAge: pulseAge,
            celebrateAge: celebrateAge,
            lightTime: time,
            spectrum: moment.isStill ? [] : moment.spectrum,
            pace: pace(
                isStill: moment.isStill, savesPower: moment.savesPower,
                busy: entering || pulseAge != nil || celebrateAge != nil || tilting,
                drifts: hanging.moves || moment.time < fadeIn || moment.energy > quietEnergy
                    || moment.spectrum.contains { Double($0) > quietEnergy }
            )
        )
    }

    private static func pace(isStill: Bool, savesPower: Bool, busy: Bool, drifts: Bool) -> MidgarStagePace {
        if isStill { return .rest }
        if savesPower { return busy ? .calm : .rest }
        if busy { return .full }
        return drifts ? .calm : .rest
    }

    /// How long ago `began` was, while it lasts. A display that changes its rate can date a frame a little before
    /// the one it follows, so a moment just ahead of the clock counts as now.
    private static func age(since began: Double?, at time: Double, lasting length: Double, isStill: Bool) -> Double? {
        guard !isStill, let began, time - began > -clockSlack else { return nil }
        let age = max(time - began, 0)
        return age < length ? age : nil
    }

    static let clockSlack = 0.1

    // MARK: Hanging the cards

    private struct Hanging {
        var poses: [MidgarHeroPose]
        var focus: (Double, Double, Double, Double)
        var group: (Double, Double, Double)
        /// Whether a card moves steadily enough to need more than the resting rate.
        var moves: Bool
        /// The card in front, where one is.
        var front: Int?
    }

    private static func hang(_ shapes: [Double], look: MidgarHeroLook, time: Double, hand: FanHand, entered: Double, aspect: Double) -> Hanging {
        switch look.arrangement {
        case .spotlight:
            return spotlight(shapes, look: look, time: time, entered: entered, aspect: aspect)
        case .fan:
            return shapes.count < 2
                ? spotlight(shapes, look: look, time: time, entered: entered, aspect: aspect)
                : fan(shapes, look: look, time: time, hand: hand, entered: entered, aspect: aspect)
        case .orbit:
            return shapes.count < 4
                ? hang(shapes, look: with(look, .fan), time: time, hand: hand, entered: entered, aspect: aspect)
                : orbit(shapes, look: look, time: time, entered: entered, aspect: aspect)
        case .wall(let columns):
            return shapes.count < 4
                ? hang(shapes, look: with(look, .fan), time: time, hand: hand, entered: entered, aspect: aspect)
                : wall(shapes, columns: columns, time: time, entered: entered, aspect: aspect)
        }
    }

    private static func with(_ look: MidgarHeroLook, _ arrangement: MidgarHeroLook.Arrangement) -> MidgarHeroLook {
        var changed = look
        changed.arrangement = arrangement
        return changed
    }

    /// The height a card of `shape` gets when it may take `share` of the stage's height and `widthShare` of its
    /// width.
    private static func height(of shape: Double, share: Double, widthShare: Double, aspect: Double) -> Double {
        min(2 * share, 2 * aspect * widthShare / max(shape, 0.05))
    }

    /// One card floating in the middle, swaying a little and catching the light now and then.
    private static func spotlight(_ shapes: [Double], look: MidgarHeroLook, time: Double, entered: Double, aspect: Double) -> Hanging {
        let tall = height(of: shapes[0], share: look.cardHeight, widthShare: 0.8, aspect: aspect)
        var pose = MidgarHeroPose(
            card: 0,
            y: 0.03 * sin(time * 0.9),
            yaw: 0.13 * sin(time * 0.45),
            pitch: 0.07 * sin(time * 0.37 + 1),
            roll: 0.02 * sin(time * 0.31 + 2),
            height: tall,
            gloss: glossSweep(at: time)
        )
        arrive(&pose, after: entered)
        return Hanging(
            poses: [pose],
            focus: (0, pose.y, tall * shapes[0] / 2, tall / 2),
            group: (0, 0, 0),
            moves: pose.gloss != MidgarHeroPose.noGloss,
            front: 0
        )
    }

    static let fanCycle = 4.2
    static let fanMove = 0.9
    static let mostFanned = 5

    /// Where a fanned hand is: how many cards along, the card it rests on or is on its way to, whether it is
    /// moving on, and how long it has rested.
    struct FanHand: Equatable {
        var phase: Double
        var heading: Double
        var moving: Bool
        var within: Double
    }

    /// The hand at `time`. Left alone it moves along by one card every `fanCycle`; a turn asked for from outside
    /// flies it to its card, and the hand then carries on from there as if its clock had started over. A still
    /// stage shows the first card, or the one a turn asked for, without the flight.
    static func fanHand(at time: Double, turn: MidgarHeroTurn?, isStill: Bool) -> FanHand {
        guard let turn else { return restingHand(at: isStill ? 0 : time) }
        if isStill { return FanHand(phase: turn.to, heading: turn.to, moving: false, within: 0) }
        let since = time - turn.at
        guard since >= fanMove else {
            let flown = smooth(max(since, 0) / fanMove)
            return FanHand(phase: turn.from + (turn.to - turn.from) * flown, heading: turn.to, moving: true, within: 0)
        }
        let after = restingHand(at: since - fanMove)
        return FanHand(phase: turn.to + after.phase, heading: turn.to + after.heading, moving: after.moving, within: after.within)
    }

    private static func restingHand(at time: Double) -> FanHand {
        let turn = time / fanCycle
        let rested = floor(turn)
        let within = (turn - rested) * fanCycle
        let moving = within > fanCycle - fanMove
        return FanHand(
            phase: rested + (moving ? smooth((within - (fanCycle - fanMove)) / fanMove) : 0),
            heading: rested + (moving ? 1 : 0), moving: moving, within: within
        )
    }

    /// The turn that brings `card` of `count` to the front by the shorter way round, asked for at `time` of a
    /// hand that last heard `turn`. Nil where there is no hand to turn, and where the card is in front or on its
    /// way there already.
    public static func turn(to card: Int, of count: Int, at time: Double, after turn: MidgarHeroTurn?, isStill: Bool = false) -> MidgarHeroTurn? {
        guard count > 1, (0..<count).contains(card) else { return nil }
        let hand = fanHand(at: time, turn: turn, isStill: isStill)
        guard front(of: count, at: hand.heading) != card else { return nil }
        let way = wrapped(Double(card) - hand.phase, around: Double(count))
        return MidgarHeroTurn(from: hand.phase, to: (hand.phase + way).rounded(), at: time)
    }

    /// The turn that moves a hand of `count` along by `steps` cards from the one nearest the front.
    public static func turn(by steps: Int, of count: Int, at time: Double, after turn: MidgarHeroTurn?, isStill: Bool = false) -> MidgarHeroTurn? {
        guard count > 1 else { return nil }
        let hand = fanHand(at: time, turn: turn, isStill: isStill)
        return MidgarHeroTurn(from: hand.phase, to: hand.heading + Double(steps), at: time)
    }

    /// The card a hand of `count` holds in front once it is `along` cards along.
    static func front(of count: Int, at along: Double) -> Int {
        let card = Int(along.rounded()) % count
        return card < 0 ? card + count : card
    }

    /// A hand of cards. Every few seconds the hand moves along by one, so each card takes the front in turn, and
    /// the card that leaves one end comes back at the other, unseen. At most `mostFanned` show at once; the rest
    /// wait their turn out of sight. Two cards keep a side each instead, the first on the left and the second on
    /// the right: the one behind peeks out beside the one in front, and they pass without crossing.
    private static func fan(_ shapes: [Double], look: MidgarHeroLook, time: Double, hand: FanHand, entered: Double, aspect: Double) -> Hanging {
        let count = shapes.count
        let isPair = count == 2
        let shown = min(count, mostFanned)
        let reach = Double(shown - 1) / 2
        let farthest = Double(shown) / 2 - 0.62
        var poses: [MidgarHeroPose] = []
        var front = (y: 0.0, halfWidth: 0.0, halfHeight: 0.0, nearness: -Double.infinity)
        for index in 0..<count {
            let around = wrapped(Double(index) - hand.phase, around: Double(count))
            let away = abs(around)
            let seat = isPair ? (index == 0 ? -away : away) : around
            let opacity = isPair ? 1 : 1 - smooth((away - farthest) / 0.5)
            guard opacity > 0.001 else { continue }
            let tall = height(of: shapes[index], share: look.cardHeight * 0.94, widthShare: 0.56, aspect: aspect) * (1 - 0.08 * away)
            let wide = tall * shapes[index]
            let spread = reach > 0 ? min(0.62 * wide, (aspect * 0.9 - wide * 0.4) / max(reach, 1)) : 0
            var pose = MidgarHeroPose(
                card: index,
                x: seat * spread,
                y: -0.04 * pow(away, 1.3) + 0.022 * sin(time * 0.8 + Double(index) * 1.7),
                z: -0.55 * away,
                yaw: -0.30 * seat + 0.05 * sin(time * 0.4 + Double(index)),
                pitch: 0.04 * sin(time * 0.33 + Double(index) * 2.1),
                roll: -0.10 * seat,
                height: tall,
                opacity: opacity,
                blur: min(1, 0.45 * away),
                dim: min(0.5, 0.26 * away),
                gloss: away < 0.3 && !hand.moving ? glossSweep(at: hand.within + 2.4) : MidgarHeroPose.noGloss
            )
            arrive(&pose, after: entered - 0.08 * away)
            poses.append(pose)
            let nearness = 1 - away
            if nearness > front.nearness {
                front = (pose.y, wide / 2, tall / 2, nearness)
            }
        }
        let sweeping = poses.contains { $0.gloss != MidgarHeroPose.noGloss }
        return Hanging(
            poses: poses,
            focus: (0, front.y, front.halfWidth, front.halfHeight),
            group: (0, 0, 0),
            moves: hand.moving || sweeping,
            front: self.front(of: count, at: hand.heading)
        )
    }

    static let orbitSecondsPerCard = 3.8
    static let mostOrbiting = 9

    /// Cards on a ring that turns without stopping, each one growing and sharpening as it comes round to the front.
    private static func orbit(_ shapes: [Double], look: MidgarHeroLook, time: Double, entered: Double, aspect: Double) -> Hanging {
        let count = min(shapes.count, mostOrbiting)
        let radius = aspect * 0.8
        let turn = -2 * Double.pi * time / (orbitSecondsPerCard * Double(count))
        var poses: [MidgarHeroPose] = []
        var front = (card: 0, halfWidth: 0.0, halfHeight: 0.0, nearness: -1.0)
        for index in 0..<count {
            let angle = wrapped(2 * Double.pi * Double(index) / Double(count) + turn, around: 2 * Double.pi)
            let depth = (1 - cos(angle)) / 2
            let widest = radius * sin(2 * Double.pi / Double(count)) * 1.12 / (2 * aspect)
            let tall = height(of: shapes[index], share: look.cardHeight * 0.9, widthShare: min(0.5, widest), aspect: aspect) * (1 - 0.14 * depth)
            var pose = MidgarHeroPose(
                card: index,
                x: radius * sin(angle),
                y: 0.02 * sin(time * 0.7 + Double(index) * 1.3),
                z: radius * 0.95 * (cos(angle) - 1),
                yaw: angle * 0.72,
                height: tall,
                opacity: 1 - smooth((depth - 0.5) / 0.22),
                blur: min(1, 1.7 * depth),
                dim: min(0.6, 0.9 * depth)
            )
            arrive(&pose, after: entered - 0.25 * depth)
            poses.append(pose)
            if 1 - depth > front.nearness {
                front = (index, tall * shapes[index] / 2, tall / 2, 1 - depth)
            }
        }
        return Hanging(poses: poses, focus: (0, 0, front.halfWidth, front.halfHeight), group: (0, 0, 0), moves: true, front: front.card)
    }

    static let wallGap = 0.075
    static let wallSpeed = 0.085
    /// How far a column runs before it repeats: longer than the leaning wall ever shows at once, so a card leaves
    /// at one end and comes back at the other out of sight.
    static let wallLength = 4.6

    /// A wall of cards that leans away from the viewer, its columns sliding past each other.
    private static func wall(_ shapes: [Double], columns: Int, time: Double, entered: Double, aspect: Double) -> Hanging {
        let columns = min(max(columns, 2), 5)
        let span = 2 * aspect * 1.42
        let wide = (span - Double(columns - 1) * wallGap) / Double(columns)
        var poses: [MidgarHeroPose] = []
        for column in 0..<columns {
            let cards = stride(from: column, to: shapes.count, by: columns).map { $0 }
            guard !cards.isEmpty else { continue }
            let run = cards.reduce(0.0) { $0 + wide / max(shapes[$1], 0.05) + wallGap }
            let repeats = max(Int((wallLength / run).rounded(.up)), 1)
            let length = run * Double(repeats)
            let direction = column.isMultiple(of: 2) ? 1.0 : -1.0
            let slide = direction * wallSpeed * time + Double(column) * 0.61
            var offset = 0.0
            for lap in 0..<repeats {
                for card in cards {
                    let tall = wide / max(shapes[card], 0.05)
                    let middle = offset + tall / 2
                    offset += tall + wallGap
                    var pose = MidgarHeroPose(
                        card: card,
                        x: (Double(column) - Double(columns - 1) / 2) * (wide + wallGap),
                        y: wrapped(middle + slide, around: length),
                        height: tall,
                        dim: 0.1
                    )
                    arrive(&pose, after: entered - 0.07 * Double(column) - 0.03 * Double(lap))
                    poses.append(pose)
                }
            }
        }
        return Hanging(poses: poses, focus: (0, 0, aspect * 0.5, 0.42), group: (0.40, -0.30, -0.13), moves: true, front: nil)
    }

    // MARK: Motion

    /// Brings a card in: it fades up, grows the last of its size and tips forward into place.
    private static func arrive(_ pose: inout MidgarHeroPose, after seconds: Double) {
        guard seconds < entrance + 0.6 else { return }
        let settled = spring(max(seconds, 0) / entrance)
        pose.opacity *= smooth(seconds / 0.16)
        pose.height *= 0.86 + 0.14 * settled
        pose.y -= 0.14 * (1 - settled)
        pose.pitch += 0.22 * (1 - settled)
    }

    static let breathLength = 0.55

    /// Swells the nearest cards for a moment when the stage pulses or celebrates, the way a pressed thing answers.
    private static func breathe(_ poses: inout [MidgarHeroPose], pulseAge: Double?, celebrateAge: Double?) {
        let pulse = pulseAge.map { $0 < breathLength ? 0.035 * sin(Double.pi * $0 / breathLength) : 0 } ?? 0
        let cheer = celebrateAge.map { $0 < breathLength * 1.6 ? 0.07 * sin(Double.pi * $0 / (breathLength * 1.6)) : 0 } ?? 0
        let swell = max(pulse, cheer)
        guard swell > 0 else { return }
        for index in poses.indices {
            poses[index].height *= 1 + swell * max(1 - poses[index].blur, 0)
        }
    }

    static let glossEvery = 6.5
    static let glossLasts = 1.5

    /// Where the gloss band is at `time`: it crosses the card once every few seconds.
    private static func glossSweep(at time: Double) -> Double {
        let within = time - floor(time / glossEvery) * glossEvery
        guard within < glossLasts else { return MidgarHeroPose.noGloss }
        return -0.5 + 2 * within / glossLasts
    }

    /// 0 to 1 with a soft start and a soft landing.
    static func smooth(_ value: Double) -> Double {
        let clamped = min(max(value, 0), 1)
        return clamped * clamped * (3 - 2 * clamped)
    }

    /// 0 to 1 the way a spring settles: fast, a touch past, then home.
    static func spring(_ value: Double) -> Double {
        guard value > 0 else { return 0 }
        guard value < 1.6 else { return 1 }
        return 1 - exp(-5.6 * value) * (cos(7.2 * value) + 0.78 * sin(7.2 * value))
    }

    /// `value` folded into the half-open range of width `span` centred on zero.
    static func wrapped(_ value: Double, around span: Double) -> Double {
        let folded = (value + span / 2).truncatingRemainder(dividingBy: span)
        return (folded < 0 ? folded + span : folded) - span / 2
    }
}
