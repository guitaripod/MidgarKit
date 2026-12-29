#if os(iOS)
import MidgarCore
import MidgarMedia
import MidgarUI
import UIKit

/// A stage for pictures being made: all of the screen, with an opening in it that they come out of.
///
/// At rest the opening breathes and says what can be asked for. It takes the shape of what is being written
/// about, swallows whatever stood there when a render sets out, shows the picture coming up out of it a step
/// at a time, and breaks when it is done. Then the picture itself stands there, from edge to edge and under
/// everything else on the screen, and the opening costs nothing until it is wanted again.
///
/// Where there is a shelf to go along, a picture is dragged sideways to the one beside it, the way a photo is.
/// Where there is none on the stage, a finger goes through the light instead.
///
/// Frames are placed by hand rather than by constraints because the rectangle a render lands in is arithmetic
/// on the room there is and the shape asked for (`MediaOpening`), and a sketch replacing the last one must
/// change pixels and nothing else.
public final class MediaStageView: UIView {
    /// Somebody presses the picture that stands there.
    public var onOpen: (() -> Void)?
    /// A press on a stage with nothing to open: somebody is done with the keyboard, or wants it.
    public var onPress: (() -> Void)?
    /// A flick down on any stage: somebody is done with the keyboard.
    public var onAside: (() -> Void)?
    /// Takes the stage one along the shelf. Without somebody to ask, the stage is not dragged.
    public var onStep: ((Int) -> Void)?
    /// Whether there is anything that way.
    public var canStep: ((Int) -> Bool)?
    /// What was being made stands there now, whether it broke through or was only faded in. A clip is the client's own to
    /// play from here on.
    public var onRevealed: (() -> Void)?
    /// A clip's player, drawn in the same rectangle as the picture would be.
    public let overlay = UIView()

    /// The part of the screen it has, as whoever stands the other parts on it says.
    public var opening: MediaOpening? {
        didSet { if opening != oldValue { setNeedsLayout() } }
    }
    /// Something lies over all of it. Nothing is drawn for nobody.
    public var isCovered = false { didSet { portal?.isUnseen = isCovered } }
    /// How many times smaller than its bounds a transform shows it, as on a card in a list. It is drawn in as many pixels as that needs.
    public var shrink: CGFloat = 1 { didSet { portal?.shrink = shrink } }
    /// What it is drawn in, asked for again whenever the theme changes.
    public private(set) var look: MediaStageLook
    private let makeLook: () -> MediaStageLook
    let haptics: any MediaHapticPlaying

    static let cardRadius: CGFloat = 20
    private static let paintedRadius = 26.0
    private static let widestWords: CGFloat = 560
    /// Under this height the lines about a picture would take more than they say: the picture has it all.
    private static let wordsRoom: CGFloat = 190
    /// Under this one they are a line each, over a picture that has no height to give.
    private static let lowRoom: CGFloat = 340
    /// How far over the words the ground begins to come up.
    private static let rise: CGFloat = 84
    private static let workingGround: CGFloat = 0.82
    /// How much of the opening is seen behind words that need all the room there is.
    private static let crowded: CGFloat = 0.16
    private static let browMost: CGFloat = 0.72
    private static let floorMost: CGFloat = 0.9
    /// How much further from the words than from anything else a picture that is being painted keeps, for the
    /// light round it.
    private static let halo: CGFloat = 10

    let portal: (any MediaPortalShowing)?
    /// What stands in for the opening on a system or a machine that cannot draw it.
    private let pulse: MediaPulseView?
    /// What a sideways drag moves: the picture alone. The light stays where it is.
    let carrier = UIView()
    let content = UIView()
    private let held = UIImageView()
    /// What the picture was made from, over it while somebody looks back.
    let before = MediaBeforeView()
    private let scrim = UIView()
    private let brow = MediaVeil(.top, most: MediaStageView.browMost)
    private let floor = MediaVeil(.bottom, most: MediaStageView.floorMost)
    private let words = UIView()
    private let headline = UILabel()
    private let detail = UILabel()
    private let furniture: any MediaStageFurniture
    private(set) lazy var slide = UIPanGestureRecognizer(target: self, action: #selector(slid))
    public private(set) var state = MediaStageState()
    var light = MediaStageLight()
    var worn = MediaStageInks()
    var show = MediaStageShow()
    /// Where the opening is a circle, the frame a picture is painted in, and the one it ends up in.
    private var circle = CGRect.zero
    private var frameline = CGRect.zero
    private var place = MediaOpening.Place()
    /// Something is written over the foot of the picture, or stands there on the screen.
    private var isFooted = false

    /// The rectangle the picture is drawn in, for whatever takes hold of it: a menu, a drag, or the
    /// viewer it flies out to.
    public var pictureView: UIView { content }
    public var pictureCorner: CGFloat { content.layer.cornerRadius }

    /// Builds what a stage needs at a quiet moment, so the first one opened never waits for it.
    public static func prewarm() {
        if #available(iOS 17, *) { MediaPortalView.prewarm() }
    }

    public init(
        look: @autoclosure @escaping () -> MediaStageLook, furniture: any MediaStageFurniture,
        haptics: any MediaHapticPlaying = MediaHaptics.shared
    ) {
        makeLook = look
        self.look = look()
        self.furniture = furniture
        self.haptics = haptics
        portal = Self.makePortal()
        pulse = portal == nil ? MediaPulseView() : nil
        super.init(frame: .zero)
        clipsToBounds = true

        content.clipsToBounds = true
        content.layer.cornerCurve = .continuous
        held.contentMode = .scaleAspectFill
        held.isAccessibilityElement = false
        scrim.alpha = 0
        scrim.isUserInteractionEnabled = false
        overlay.isHidden = true
        [held, before, scrim, overlay].forEach(content.addSubview)
        content.isHidden = true

        headline.textAlignment = .center
        detail.textAlignment = .center
        detail.numberOfLines = 1
        words.isUserInteractionEnabled = false
        words.addSubview(headline)
        words.addSubview(detail)

        if let portal { addSubview(portal) }
        if let pulse { addSubview(pulse) }
        addSubview(carrier)
        carrier.addSubview(content)
        [brow, floor, words, furniture].forEach(addSubview)
        takeGestures()
        for name in [MidgarTheme.didChange, UIAccessibility.reduceMotionStatusDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(worldChanged), name: name, object: nil)
        }
        redress()
    }

    private static func makePortal() -> (any MediaPortalShowing)? {
        guard #available(iOS 17, *), MediaPortalView.isSupported else { return nil }
        return MediaPortalView(seed: .random(in: .min ... .max))
    }

    /// What the opening cost since this was last asked, for whoever measures it.
    public func tally() -> MediaPortalTally { portal?.tally() ?? MediaPortalTally() }

    /// Takes the colours and letters in again, after whoever owns them changed what they are.
    public func redress() {
        look = makeLook()
        backgroundColor = look.ground
        scrim.backgroundColor = look.ground
        for veil in [brow, floor] { veil.ground = look.ground }
        dress()
        furniture.restyle()
        apply(state)
    }

    @objc private func worldChanged(_ note: Notification) {
        if note.name == MidgarTheme.didChange { redress() } else { apply(state) }
    }

    public override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        guard previous?.userInterfaceStyle != traitCollection.userInterfaceStyle
            || previous?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory
            || previous?.accessibilityContrast != traitCollection.accessibilityContrast
            || worn != MediaStageInks(look, traitCollection)
        else { return }
        redress()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not available") }

    public override func layoutSubviews() {
        super.layoutSubviews()
        portal?.frame = bounds
        brow.isHidden = bounds.isEmpty
        let room = opening ?? MediaOpening(clear: MediaRect(bounds), reach: MediaRect(bounds))
        let clear = CGRect(room.clear)
        let said = placeWords(in: clear)
        place = room.picture(ratio: Double(state.ratio), over: Double(said))
        frameline = CGRect(room.frame(ratio: Double(state.ratio), over: Double(said > 0 ? said + Self.halo : 0)))
        carrier.setFrameKeepingTransform(bounds)
        content.setFrameKeepingTransform(CGRect(place.rect))
        content.layer.cornerRadius = place.isCard ? Self.cardRadius : 0
        for part in [held, before, scrim, overlay] { part.frame = content.bounds }
        furniture.frame = bounds
        let calm = CGRect(room.calm(over: Double(said)))
        let left = furniture.isHidden ? calm : furniture.place(in: calm, frame: frameline)
        let isCrowded = left.isEmpty && !calm.isEmpty
        circle = isCrowded ? calm : left
        portal?.alpha = isCrowded ? Self.crowded : 1
        placeVeils(in: clear, said: said)
        pulse?.frame = calm
        tellPortal()
    }

    /// The ground comes up over a picture under the bars and under the words. A picture that ends behind one of them is all
    /// ground by the time it ends, so no edge is drawn through what is written there. One that ends over the words is left
    /// whole, and the ground begins where it ends.
    private func placeVeils(in clear: CGRect, said: CGFloat) {
        let picture = CGRect(place.rect)
        let rise = min(Self.rise, clear.height * 0.2)
        let brink = clear.minY + 24
        let startsUnder = !place.isCard && picture.minY > 1 && picture.minY < brink
        let below = startsUnder ? max(brink, picture.minY + rise * 0.6) : brink
        brow.most = startsUnder ? 1 : Self.browMost
        brow.reach = startsUnder ? below - picture.minY : nil
        brow.frame = CGRect(x: 0, y: 0, width: bounds.width, height: below)
        isFooted = said > 0 || picture.maxY > clear.maxY + 1
        let brim = clear.maxY - said
        var top = brim - rise
        let endsUnder = !place.isCard && picture.maxY > brim && picture.maxY < bounds.maxY - 1
        if endsUnder { top = min(top, picture.maxY - rise) }
        let endsOver = state.holdsPicture && picture.maxY > top && picture.maxY <= brim
        if endsOver { top = picture.maxY }
        floor.most = endsUnder ? 1 : Self.floorMost
        floor.reach = endsUnder ? min(rise + said * 0.3, picture.maxY - top) : brim - top + said * 0.3
        floor.frame = CGRect(x: 0, y: top, width: bounds.width, height: max(0, bounds.maxY - top))
    }

    /// Stands the words at the foot of the clear part and says how much of it they take.
    private func placeWords(in clear: CGRect) -> CGFloat {
        let isShort = clear.height < Self.wordsRoom && !state.isWorking
        let hasWords = !(headline.isHidden && detail.isHidden) && !isShort
        let isNew = words.isHidden
        words.isHidden = !hasWords
        guard hasWords else { return 0 }
        headline.numberOfLines = clear.height < Self.lowRoom ? 1 : 2
        let width = max(1, min(clear.width - 2 * 16, Self.widestWords))
        let room = CGSize(width: width, height: .greatestFiniteMagnitude)
        var top: CGFloat = 0
        UIView.performWithoutAnimation {
            for label in [headline, detail] where !label.isHidden {
                let height = ceil(label.sizeThatFits(room).height)
                label.frame = CGRect(x: 0, y: top, width: width, height: height)
                top += height + 2
            }
        }
        let height = top - 2
        let foot = CGRect(
            x: clear.midX - width / 2, y: clear.maxY - height - 8, width: width, height: height)
        guard isNew else {
            words.stand(in: foot)
            return height + 8 + 4
        }
        UIView.performWithoutAnimation { words.frame = foot }
        if window != nil, !show.isLanding {
            words.layer.opacity = 0
            hush(false)
        }
        return height + 8 + 4
    }

    /// Goes from what it showed to what is told now.
    public func apply(_ next: MediaStageState) {
        let previous = state
        state = next
        write(next)
        furniture.apply(next, look: look)
        pulse?.show(next, look: look)
        take(next, after: previous)
        shine()
        slide.isEnabled = onStep != nil && next.holdsPicture
        offerBefore(next)
        isAccessibilityElement = furniture.isHidden
        accessibilityLabel = next.spoken ?? next.sentence ?? next.caption
        accessibilityTraits = next.isOpenable
            ? [.image, .button] : (next.isWorking ? .updatesFrequently : .staticText)
        setNeedsLayout()
    }

    /// One place for everything that is said about what is on the stage: what a finished picture was made from
    /// and what it cost, or what a render is doing and what for. A line that counts keeps its width.
    private func write(_ next: MediaStageState) {
        let line: String?
        let under: String?
        var ink = look.label
        switch next.face {
        case .finished: (line, under) = (next.caption, next.facts)
        case .waiting: (line, under) = (next.sentence, next.note ?? next.caption)
        case .painting: (line, under) = (next.sentence, next.caption)
        case .stopped:
            (line, under) = next.picture == nil ? (nil, nil) : (next.sentence, nil)
            ink = look.warning
        case .empty, .failed: (line, under) = (nil, nil)
        }
        headline.isHidden = (line ?? "").isEmpty
        detail.isHidden = (under ?? "").isEmpty
        let font = next.face == .finished ? look.headline() : look.strong()
        headline.attributedText = MediaStageLook.written(line, in: next.isWorking ? font.withEvenDigits : font, color: ink)
        headline.lineBreakMode = .byTruncatingTail
        detail.attributedText = MediaStageLook.written(under, in: look.detail(), color: look.quiet)
        detail.lineBreakMode = .byTruncatingTail
    }

    /// Puts pixels on the stage without a word about how they got there.
    func hold(_ picture: UIImage?) {
        if !Self.isSame(held.image, picture) { held.image = picture }
        held.isHidden = picture == nil
        overlay.isHidden = !state.overlayVisible
        scrim.alpha = picture == nil ? 0 : state.dim
        sinkLight()
    }

    /// The middle of the opening a render sets out from.
    var openingCentre: CGPoint { CGPoint(x: circle.midX, y: circle.midY) }

    /// Whether there is a picture under the bars and the words, which then need their ground. Words over a render
    /// that is out need less of it: what shines there is light, and it is to be seen going by.
    func sinkLight(animated: Bool = true) {
        let isUnder = !content.isHidden && !show.isLanding && !place.isCard
        let isOver = state.isWorking && !words.isHidden && !show.isLanding
        let moves = animated && window != nil
        brow.show(isUnder ? 1 : 0, animated: moves)
        floor.show(isUnder && isFooted ? 1 : isOver ? Self.workingGround : 0, animated: moves)
    }

    /// Whether two images draw the same decoded picture, whichever wrapper each came in.
    static func isSame(_ one: UIImage?, _ other: UIImage?) -> Bool {
        if one === other { return true }
        guard let mine = one?.cgImage, let theirs = other?.cgImage else { return false }
        return mine === theirs
    }

    /// The words step back while a picture comes through, and are there again once it stands.
    func hush(_ isHushed: Bool) {
        words.layer.glide("opacity", to: Float(isHushed ? 0 : 1), in: window == nil ? 0 : isHushed ? 0.12 : 0.3)
    }

    /// Says to the opening where everything is now.
    private func tellPortal() {
        guard let portal, !bounds.isEmpty else { return }
        portal.read(
            MediaPortalReading(
                phase: phase, seed: state.render.map(MediaPortalTemper.seed) ?? 0, progress: show.progress(of: state),
                step: state.step, others: state.others,
                frame: phase == .holding ? place.rect : MediaRect(frameline),
                corner: phase == .holding ? (place.isCard ? Double(Self.cardRadius) : 0) : Self.paintedRadius,
                room: MediaRect(circle),
                well: MediaPoint(
                    x: opening.map { $0.clear.midX } ?? Double(bounds.midX), y: Double(wellHeight)),
                width: Double(bounds.width), height: Double(bounds.height),
                isStill: UIAccessibility.isReduceMotionEnabled, isLong: state.isLong))
        sinkLight()
    }

    /// Where the words are written, which is what falls into the opening once they are sent.
    private var wellHeight: CGFloat {
        guard let opening else { return bounds.maxY }
        return CGFloat(min(opening.reach.maxY + 56, Double(bounds.maxY)))
    }

    private var phase: MediaPortalReading.Phase {
        switch state.face {
        case .empty: return state.isFramed ? .framed : .calling
        case .waiting: return state.render == nil ? .framed : state.isRipening ? .ripening : .summoning
        case .painting: return state.isRipening ? .ripening : .painting
        case .finished: return .holding
        case .failed: return state.picture == nil ? .spent : .holding
        case .stopped: return state.picture == nil ? .closed : .holding
        }
    }
}
#endif
