#if canImport(UIKit) && os(iOS)
import MidgarCore
import MidgarStage
import UIKit

/// The app's top tier fused into the top of the panel: a dark ground in the tier's tint that runs from the panel's top
/// edge, behind the head, down past the tier's action and fades into the glass, with the paywall's hero hung in it
/// where the tier's card in the list leaves room. It moves with that card as the list scrolls and folds into the bar
/// behind the head once the card has gone under it, so the head keeps standing on the tier's colour. The hero draws only
/// while the panel shows and some of it is in sight below the head.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarCrown: UIView {
    private let ground = CAGradientLayer()
    private var hero: MidgarHeroView?
    private var shown: MidgarSidebarPremium?
    private var loading: Task<Void, Never>?
    private var placed: Placement?
    private var inSight = false
    private var laidWidth: CGFloat = 0
    private var told: String?

    /// Where the hero's pictures come from: the panel, which asks the app once for each and keeps them.
    var cards: ((MidgarSidebarPremium) async -> [MidgarHeroCard])?

    /// Called whenever another card takes the front of the hand, with its id.
    var onFront: ((String) -> Void)?

    /// Whether the panel is out, even in part.
    var panelShows = false {
        didSet {
            placeHero()
            liftStatusBar()
        }
    }

    private let statusBar = MidgarStatusBarLift()

    /// Whether the clock and icons turn light over the crown. A column of a wide window covers only one end of the status
    /// bar, which then stays as the app has it.
    var lightsStatusBar = true

    /// When the hero last swelled for an opening panel, so a panel opened again and again stays calm.
    private static var lastWelcome: ContinuousClock.Instant?

    /// Where the tier's card and the head stand, in the crown's own space, and how far the list has scrolled.
    struct Placement: Equatable {
        var card: CGRect
        var scrolled: CGFloat
        var bar: CGFloat
        var statusBar: CGFloat
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        layer.addSublayer(ground)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (crown: MidgarSidebarCrown, _: UITraitCollection) in
            crown.paintGround()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// The card in front of the hand, or on its way there.
    var front: String? { hero?.front }

    /// Shows the tier `premium`, or nothing.
    func show(_ premium: MidgarSidebarPremium?) {
        isHidden = premium == nil
        guard let premium else {
            shown = nil
            loading?.cancel()
            placeHero()
            liftStatusBar()
            return
        }
        let hero = hero ?? makeHero(premium.look)
        hero.look = premium.look
        let changed = shown?.cards != premium.cards || shown?.symbol != premium.symbol || shown?.tint != premium.tint
        let repaint = shown?.tint != premium.tint
        shown = premium
        if repaint { paintGround() }
        placeHero()
        liftStatusBar()
        guard changed, let cards else { return }
        loading?.cancel()
        loading = Task { [weak self, weak hero] in
            let hung = await cards(premium)
            guard !Task.isCancelled, let hero, self?.shown == premium else { return }
            hero.show(hung)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        liftStatusBar()
    }

    /// The clock and icons turn light while the panel shows the crown's dark ground under them.
    private func liftStatusBar() {
        statusBar.set(lightsStatusBar && panelShows && shown != nil, over: window)
    }

    #if DEBUG
    /// Whether the status bar is lit over the crown now, for tests.
    var liftsStatusBar: Bool { statusBar.isLifted }
    #endif

    private func makeHero(_ look: MidgarHeroLook) -> MidgarHeroView {
        let hero = MidgarHeroView(label: "Sidebar crown", look: look)
        hero.onFront = { [weak self] id in self?.onFront?(id) }
        hero.surface = .dark
        hero.reachesTop = false
        hero.isOutOfSight = true
        addSubview(hero)
        self.hero = hero
        return hero
    }

    /// Lays the crown out around the tier's card where it stands now: the hero keeps its size and moves with the card,
    /// the ground stretches from the panel's top to under the card's action, and neither shrinks past the head.
    func place(_ placement: Placement) {
        guard placement != placed else { return }
        let resized = placed.map { $0.card.size != placement.card.size || $0.bar != placement.bar || $0.statusBar != placement.statusBar } ?? true
        placed = placement
        let band = MidgarSidebarStyle.premiumNameBand
        let size = CGSize(width: bounds.width, height: MidgarSidebarStyle.premiumStageHeight - band)
        let restTop = placement.card.minY + placement.scrolled + band
        if let hero {
            if hero.bounds.size != size || resized {
                hero.bounds = CGRect(origin: .zero, size: size)
                hero.bleed = UIEdgeInsets(top: max(restTop, 0), left: 0, bottom: MidgarSidebarStyle.premiumBleed.bottom, right: 0)
            }
            let top = placement.card.minY + band
            hero.center = CGPoint(x: size.width / 2, y: top + size.height / 2)
            let sight = min(max((top + size.height - placement.bar) / size.height, 0), 1)
            hero.alpha = sight
            inSight = sight > 0
        }
        paintGround()
        placeHero()
    }

    /// A crown that changed width lays its hero and ground out again where the card stood.
    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width != laidWidth else { return }
        laidWidth = bounds.width
        guard let placement = placed else { return }
        placed = nil
        place(placement)
    }

    /// The ground: the tier's deep tint from the panel's very top behind the status bar and the head, the stage's black
    /// from there down to the action, then clear. The status bar turns light over it in either appearance.
    private func paintGround() {
        guard let placement = placed, let premium = shown else { return }
        let fade = MidgarSidebarStyle.premiumCrownFade
        let bottom = max(placement.bar + fade, placement.card.maxY)
        let height = max(bottom, 1)
        let colors = MidgarSidebarStyle.crownGround(premium.tint)
        let floor = height - fade
        let lit = placement.card.minY + MidgarSidebarStyle.premiumStageHeight * 0.6
        let base = Self.mix(colors.deep, colors.ground, by: min(max((lit - placement.bar) / (lit - placement.card.minY), 0), 1))
        var stops: [(CGFloat, UIColor)] = [
            (0, colors.deep),
            (placement.statusBar, colors.deep),
            (max(placement.bar, lit), base),
            (floor, base),
        ]
        for step in 1...4 {
            let share = CGFloat(step) / 4
            stops.append((floor + fade * share, base.withAlphaComponent(pow(1 - share, 1.6))))
        }
        var last: CGFloat = 0
        let locations = stops.map { stop -> NSNumber in
            last = min(max(stop.0 / height, last), 1)
            return NSNumber(value: Double(last))
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ground.frame = CGRect(x: 0, y: 0, width: bounds.width, height: height)
        ground.colors = stops.map(\.1.cgColor)
        ground.locations = locations
        CATransaction.commit()
    }

    /// `from` turned `share` of the way to `to`: the ground's black under a card in view, the tint's deep shade once the
    /// card has folded into the bar.
    private static func mix(_ from: UIColor, _ to: UIColor, by share: CGFloat) -> UIColor {
        var a = (r: CGFloat(0), g: CGFloat(0), b: CGFloat(0), o: CGFloat(0))
        var b = a
        from.getRed(&a.r, green: &a.g, blue: &a.b, alpha: &a.o)
        to.getRed(&b.r, green: &b.g, blue: &b.b, alpha: &b.o)
        return UIColor(red: a.r + (b.r - a.r) * share, green: a.g + (b.g - a.g) * share, blue: a.b + (b.b - a.b) * share, alpha: 1)
    }

    private func placeHero() {
        hero?.isOutOfSight = !(panelShows && inSight && shown != nil)
        tellCampaign()
    }

    /// Says once each time the panel comes out that the crown wears a campaign, once some of it is in sight.
    private func tellCampaign() {
        guard panelShows else {
            told = nil
            return
        }
        guard inSight, let campaign = shown?.campaign, campaign != told else { return }
        told = campaign
        MidgarSidebarOffers.shown?(campaign)
    }

    /// The panel came to rest open with the hero in sight: it swells once, at most once a minute.
    func welcome() {
        guard let hero, panelShows, inSight, shown != nil else { return }
        let now = ContinuousClock.now
        if let last = Self.lastWelcome, now - last < MidgarSidebarStyle.premiumWelcomeEvery { return }
        Self.lastWelcome = now
        hero.pulse()
    }

    #if DEBUG
    /// Whether the hero is drawing now, for tests.
    var heroDraws: Bool { hero.map { !$0.isOutOfSight } ?? false }

    /// How far down the panel the ground reaches now, for tests.
    var groundDepth: CGFloat { ground.frame.maxY }
    #endif
}

/// The tier the person owns, glowing at the floor of the panel: the paywall's light and motes rising from the bottom
/// edge behind the foot and fading out a little way up, over the list and taking none of its room. It draws only while
/// the panel shows. A spectrum look plays the music the app hears, asking for it only while it draws.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarFloor: UIView {
    private var hero: MidgarHeroView?
    private let wash = CAGradientLayer()
    private var listening: CADisplayLink?

    var panelShows = false {
        didSet { placeHero() }
    }

    /// Where a spectrum floor hears the music.
    var listen: (() -> MidgarHeroSound?)? {
        didSet { placeHero() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        wash.startPoint = CGPoint(x: 0.5, y: 1)
        wash.endPoint = CGPoint(x: 0.5, y: 0)
        layer.addSublayer(wash)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Lights the floor in `look`, or puts it out.
    func show(_ look: MidgarHeroLook?) {
        isHidden = look == nil
        if let look {
            paintWash(look)
            if let hero {
                hero.look = look
                if look.atmosphere != .spectrum { hero.sound = .silence }
            } else {
                let hero = MidgarHeroView(label: "Sidebar floor", look: look)
                hero.reachesTop = false
                hero.bleed = UIEdgeInsets(top: MidgarSidebarStyle.floorRise, left: 0, bottom: 0, right: 0)
                hero.isOutOfSight = true
                addSubview(hero)
                self.hero = hero
                setNeedsLayout()
            }
        }
        placeHero()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let height = MidgarSidebarStyle.floorHeight
        let frame = CGRect(x: 0, y: bounds.height - height, width: bounds.width, height: height)
        if hero?.frame != frame { hero?.frame = frame }
        let reach = height + MidgarSidebarStyle.floorRise
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wash.frame = CGRect(x: 0, y: bounds.height - reach, width: bounds.width, height: reach)
        CATransaction.commit()
    }

    /// A wash of the look's first colour rising from the floor under the light, so the glow reads on light glass too.
    private func paintWash(_ look: MidgarHeroLook) {
        guard let first = look.palette.first else {
            wash.colors = nil
            return
        }
        let color = UIColor(red: first.red, green: first.green, blue: first.blue, alpha: 1)
        wash.colors = [0.34, 0.2, 0.07, 0].map { color.withAlphaComponent($0).cgColor }
        wash.locations = [0, 0.35, 0.7, 1]
    }

    private func placeHero() {
        let draws = panelShows && !isHidden
        hero?.isOutOfSight = !draws
        let listens = draws && listen != nil && hero?.look.atmosphere == .spectrum && !UIAccessibility.isReduceMotionEnabled
        listens ? startListening() : stopListening()
    }

    private func startListening() {
        guard listening == nil else { return }
        let link = CADisplayLink(target: MidgarSidebarFloorEar(self), selector: #selector(MidgarSidebarFloorEar.hear(_:)))
        link.preferredFrameRateRange = MidgarFrameRate.ambient.range(on: self)
        link.add(to: .main, forMode: .common)
        listening = link
        hear()
    }

    private func stopListening() {
        guard let link = listening else { return }
        link.invalidate()
        listening = nil
        hero?.sound = .silence
    }

    fileprivate func hear() {
        hero?.sound = listen?() ?? .silence
    }

    #if DEBUG
    var heroDraws: Bool { hero.map { !$0.isOutOfSight } ?? false }
    var listens: Bool { listening != nil }
    #endif
}

/// Holds the floor for its display link without keeping it alive, since a display link keeps its target.
@available(iOS 17.0, *)
@MainActor
private final class MidgarSidebarFloorEar: NSObject {
    private weak var floor: MidgarSidebarFloor?

    init(_ floor: MidgarSidebarFloor) {
        self.floor = floor
    }

    @objc func hear(_ link: CADisplayLink) {
        guard let floor else { return link.invalidate() }
        floor.hear()
    }
}
#endif
