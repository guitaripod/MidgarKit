#if canImport(UIKit) && os(iOS)
import MidgarCore
import UIKit

/// The app's icon as a solid thing, for the sidebar's head: a picture of it at rest and a sheet of its half turn. An app
/// has one by carrying the two files `tools/icons/build.py sidebar` renders among its resources; without them the head
/// shows the flat icon.
@available(iOS 17.0, *)
@MainActor
struct MidgarSidebarIcon {
    static let stillName = "SidebarIcon"
    static let sheetName = "SidebarIconTurn"
    static let fileType = "webp"

    /// The running app's own, read once. Tests and the gallery put another in its place.
    static var app = MidgarSidebarIcon(bundle: .main)

    let still: UIImage
    let sheet: URL

    init?(bundle: Bundle) {
        guard let still = bundle.url(forResource: Self.stillName, withExtension: Self.fileType).flatMap({ UIImage(contentsOfFile: $0.path) }),
              let sheet = bundle.url(forResource: Self.sheetName, withExtension: Self.fileType) else { return nil }
        self.still = still
        self.sheet = sheet
    }

    /// The sheet drawn out in memory, off the main thread.
    nonisolated static func unrolled(_ sheet: URL) async -> CGImage? {
        await UIImage(contentsOfFile: sheet.path)?.byPreparingForDisplay()?.cgImage
    }
}

/// The steps of a turn as they lie on the sheet, `SPIN` in `tools/icons/build.py`: half a turn, row by row. Both faces of
/// an icon carry its drawing, so after half a turn it stands as it did at the start.
enum MidgarSidebarIconTurn {
    static let steps = 72
    static let across = 12
    static var down: Int { steps / across }

    /// Where on the sheet the step nearest `angle` lies, in the sheet's unit square. The angle is counted in steps and runs
    /// on past a turn, or back before it.
    static func place(at angle: Double) -> CGRect {
        let step = (Int(angle.rounded()) % steps + steps) % steps
        let size = CGSize(width: 1 / CGFloat(across), height: 1 / CGFloat(down))
        return CGRect(origin: CGPoint(x: CGFloat(step % across) * size.width, y: CGFloat(step / across) * size.height), size: size)
    }

    /// The angle nearest `angle` at which the icon faces the person.
    static func facing(_ angle: Double) -> Double {
        (angle / Double(steps)).rounded() * Double(steps)
    }
}

/// The app's icon at the sidebar's head, which turns around once when the panel has come to rest and spins with a finger
/// that drags it. Turning only moves a window over the sheet, so a frame draws nothing. The sheet is in memory from the
/// first turn until a while after the last, and nothing runs while the icon rests or the panel is shut.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarIconView: UIView {
    private struct Glide {
        let from: Double
        let to: Double
        let seconds: TimeInterval
        let ease: (Double) -> Double
        var began: CFTimeInterval?
    }

    private let icon: MidgarSidebarIcon
    private let still = UIImageView()
    private let turning = UIView()
    private var link: CADisplayLink?
    private var glide: Glide?
    private var unrolling: Task<Bool, Never>?
    private var rolling: Task<Void, Never>?
    private var held: Double?
    private var ratchet: MidgarSidebarIconRatchet?

    /// What the icon is felt through. A test listens in its place.
    static var touch: any MidgarSidebarIconTouch = MidgarSidebarIconTaps.shared

    /// How far the icon has turned, in steps.
    private(set) var angle = 0.0

    /// When an icon last turned for an opening panel, so a panel opened again and again stays calm.
    static var lastWelcome: ContinuousClock.Instant?

    /// Whether the icon turns by itself whatever the setting says, for tests; nil follows Reduce Motion.
    static var movesOverride: Bool?

    private static var moves: Bool { movesOverride ?? !UIAccessibility.isReduceMotionEnabled }

    /// Whether any of the panel is on screen. Shut, the icon faces front and lets go of its sheet.
    var panelShows = false {
        didSet {
            guard panelShows != oldValue, !panelShows else { return }
            hush()
            rest()
            rollUp()
        }
    }

    init(_ icon: MidgarSidebarIcon) {
        self.icon = icon
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        still.image = icon.still
        still.layer.minificationFilter = .trilinear
        turning.isHidden = true
        for view in [still, turning] {
            view.frame = bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(view)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Whether the icon is moving by itself.
    var isTurning: Bool { glide != nil }

    /// How long the turn under way takes.
    var turnLasts: TimeInterval { glide?.seconds ?? 0 }

    /// Whether the sheet is in memory.
    var isUnrolled: Bool { turning.layer.contents != nil }

    /// The panel has come to rest open: the icon turns around once, at most once a minute.
    func welcome() {
        guard panelShows, Self.moves, glide == nil, held == nil else { return }
        let now = ContinuousClock.now
        if let last = Self.lastWelcome, now - last < MidgarSidebarStyle.iconWelcomeEvery { return }
        Self.lastWelcome = now
        Task { [weak self] in
            guard let self, await unroll(), panelShows, glide == nil, held == nil else { return }
            glide(to: MidgarSidebarIconTurn.facing(angle) + Double(MidgarSidebarIconTurn.steps), over: MidgarSidebarStyle.iconTurn, ease: Self.slowAtBothEnds)
        }
    }

    /// Whether a finger is down on the icon, which gives a little under it.
    var isPressed = false {
        didSet {
            guard isPressed != oldValue else { return }
            let scale = isPressed ? MidgarSidebarStyle.iconPressed : 1
            UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut]) {
                for view in [self.still, self.turning] { view.transform = CGAffineTransform(scaleX: scale, y: scale) }
            }
        }
    }

    /// A finger came down on the icon and may be about to drag it.
    func expectFinger() {
        Self.touch.prepare()
        Task { [weak self] in
            guard let self, await unroll(), glide == nil, held == nil else { return }
            linger()
        }
    }

    /// A finger took hold of the icon, which stops under it.
    func take() {
        stop()
        held = angle
        ratchet = MidgarSidebarIconRatchet(at: angle, time: CACurrentMediaTime())
        Self.touch.play([MidgarSidebarIconFeel.grip])
        rolling?.cancel()
        Task { await unroll() }
    }

    /// The finger that holds the icon has moved `distance` points across it.
    func drag(by distance: CGFloat) {
        guard let held else { return }
        show(held + Double(distance) * stepsPerPoint)
        if let click = ratchet?.turn(to: angle, at: CACurrentMediaTime()) { Self.touch.play([click]) }
    }

    /// The finger let go at `velocity` points a second: the icon spins on at that speed, the longer the
    /// harder it was thrown, and comes to rest facing front.
    func letGo(at velocity: CGFloat) {
        guard held != nil else { return }
        held = nil
        ratchet = nil
        let fastest = MidgarSidebarStyle.iconFastest * Double(MidgarSidebarIconTurn.steps)
        let speed = Self.moves ? min(max(Double(velocity) * stepsPerPoint, -fastest), fastest) : 0
        let seconds = MidgarSidebarStyle.iconSettle + MidgarSidebarStyle.iconSpinsOn * abs(speed) / fastest
        let end = MidgarSidebarIconTurn.facing(angle + speed * seconds / 3)
        let start = angle
        glide(to: end, over: seconds, ease: Self.slowAtTheEnd)
        if isTurning { Self.touch.play(MidgarSidebarIconFeel.runDown(from: start, to: end, over: seconds)) }
    }

    /// A drag across the icon's own width turns it half way around.
    private var stepsPerPoint: Double {
        Double(MidgarSidebarIconTurn.steps) / Double(max(bounds.width, 1))
    }

    private static func slowAtBothEnds(_ share: Double) -> Double {
        share < 0.5 ? 4 * pow(share, 3) : 1 - pow(2 - 2 * share, 3) / 2
    }

    private static func slowAtTheEnd(_ share: Double) -> Double {
        1 - pow(1 - share, 3)
    }

    private func glide(to end: Double, over seconds: TimeInterval, ease: @escaping (Double) -> Double) {
        stop()
        guard window != nil else { return rest() }
        glide = Glide(from: angle, to: end, seconds: seconds, ease: ease)
        let link = CADisplayLink(target: MidgarSidebarIconTick(self), selector: #selector(MidgarSidebarIconTick.tick(_:)))
        link.preferredFrameRateRange = MidgarFrameRate.motion.range(on: self)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    fileprivate func tick(_ link: CADisplayLink) {
        guard var glide else { return stop() }
        let began = glide.began ?? link.timestamp
        glide.began = began
        self.glide = glide
        step(to: MidgarFilmPace.appTime(link.targetTimestamp - began))
    }

    /// Shows the glide as it is `elapsed` seconds in, and rests once it is over.
    func step(to elapsed: TimeInterval) {
        guard let glide else { return }
        let share = min(max(elapsed / glide.seconds, 0), 1)
        guard share < 1 else { return rest() }
        show(glide.from + (glide.to - glide.from) * glide.ease(share))
    }

    private func show(_ angle: Double) {
        self.angle = angle
        guard isUnrolled else { return }
        turning.layer.contentsRect = MidgarSidebarIconTurn.place(at: angle)
        turning.isHidden = false
        still.isHidden = true
    }

    private func stop() {
        link?.invalidate()
        link = nil
        glide = nil
    }

    /// Ends what a throw has still to be felt of, once nobody sees it.
    private func hush() {
        ratchet = nil
        guard held != nil || glide != nil else { return }
        Self.touch.stop()
    }

    /// Faces front, on the sharper still picture.
    private func rest() {
        stop()
        held = nil
        angle = 0
        still.isHidden = false
        turning.isHidden = true
        linger()
    }

    /// Keeps the sheet for a finger that comes back soon.
    private func linger() {
        rolling?.cancel()
        rolling = Task { [weak self] in
            try? await Task.sleep(for: MidgarSidebarStyle.iconSheetStays)
            guard !Task.isCancelled else { return }
            self?.rollUp()
        }
    }

    /// Brings the sheet into memory and says whether it is there. A finger already dragging finds the icon at its angle.
    @discardableResult
    private func unroll() async -> Bool {
        if isUnrolled { return true }
        if let unrolling { return await unrolling.value }
        let sheet = icon.sheet
        let task = Task { [weak self] in
            let picture = await MidgarSidebarIcon.unrolled(sheet)
            guard !Task.isCancelled, let self, let picture, panelShows else { return false }
            turning.layer.contents = picture
            if held != nil { show(angle) }
            return true
        }
        unrolling = task
        let isThere = await task.value
        if unrolling == task { unrolling = nil }
        return isThere
    }

    private func rollUp() {
        guard glide == nil, held == nil else { return }
        rolling?.cancel()
        rolling = nil
        unrolling?.cancel()
        unrolling = nil
        turning.layer.contents = nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window == nil else { return }
        hush()
        rest()
        rollUp()
    }
}

/// The display link's target, which holds the icon weakly and ends the link once the icon is gone.
@available(iOS 17.0, *)
@MainActor
private final class MidgarSidebarIconTick: NSObject {
    private weak var icon: MidgarSidebarIconView?

    init(_ icon: MidgarSidebarIconView) {
        self.icon = icon
    }

    @objc func tick(_ link: CADisplayLink) {
        guard let icon else { return link.invalidate() }
        icon.tick(link)
    }
}
#endif
