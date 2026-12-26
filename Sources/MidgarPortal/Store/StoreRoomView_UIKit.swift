#if os(iOS)
import MidgarOffers
import MidgarStage
import MidgarUI
import UIKit

/// The store: the owner's ring and the shelves under it, or beside it where the screen is wide. It sits over the portal's own backdrop and scrolls under the header.
@MainActor
final class StoreRoomView: UIView, UIScrollViewDelegate {
    var onWish: ((StoreRoomWish) -> Void)?
    /// A card came into sight for the first time.
    var onSeen: ((StoreRoom.Card) -> Void)?

    private let scroller = StoreScroller()
    private let columns = UIStackView()
    private let shelves = UIStackView()
    private var passes: StorePassesView?
    private var cards: [String: StoreCardView] = [:]
    private var seen: Set<String> = []
    private(set) var room = StoreRoom()
    private var isWide = false
    private let fade = CAGradientLayer()
    private lazy var width = columns.widthAnchor.constraint(equalToConstant: 320)

    /// The widest one column gets, and the room from which the ring stands beside the shelves.
    private static let column: CGFloat = 560
    private static let wide: CGFloat = 700
    private static let margin: CGFloat = 16
    private static let gap: CGFloat = 28
    private static let veil: CGFloat = 22

    override init(frame: CGRect) {
        super.init(frame: frame)
        scroller.delegate = self
        scroller.indicatorStyle = .white
        scroller.alwaysBounceVertical = true
        scroller.contentInsetAdjustmentBehavior = .never
        scroller.delaysContentTouches = false
        shelves.axis = .vertical
        shelves.spacing = Self.gap
        columns.spacing = Self.gap
        columns.alignment = .fill
        columns.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroller)
        scroller.addSubview(columns)
        NSLayoutConstraint.activate([
            columns.topAnchor.constraint(equalTo: scroller.contentLayoutGuide.topAnchor),
            columns.bottomAnchor.constraint(equalTo: scroller.contentLayoutGuide.bottomAnchor),
            columns.centerXAnchor.constraint(equalTo: scroller.frameLayoutGuide.centerXAnchor),
            columns.leadingAnchor.constraint(greaterThanOrEqualTo: scroller.contentLayoutGuide.leadingAnchor),
            width
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Puts what the room holds on the shelves. A card that stays keeps its view, so nothing flickers when one price changes.
    func show(_ next: StoreRoom) {
        guard next != room || columns.arrangedSubviews.isEmpty else { return }
        room = next
        showPasses(next.passes)
        let old = cards
        cards = [:]
        shelves.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (title, goods) in [(StoreStrings.forYou, next.forYou), (StoreStrings.gifts, next.gifts), (StoreStrings.things, next.things)] where !goods.isEmpty {
            shelves.addArrangedSubview(shelf(title, goods, reusing: old))
        }
        arrange()
    }

    private func showPasses(_ next: StoreRoom.Passes?) {
        guard let next else {
            passes?.removeFromSuperview()
            passes = nil
            return
        }
        let view = passes ?? StorePassesView(next)
        view.show(next)
        view.onOpen = { [weak self] in self?.onWish?(.passes) }
        view.onNext = { [weak self] in self?.onWish?(.nextPass) }
        passes = view
    }

    private func shelf(_ title: String, _ goods: [StoreRoom.Card], reusing old: [String: StoreCardView]) -> UIView {
        let heading = UILabel()
        heading.text = title
        heading.font = StoreFont.rounded(20, .bold, .title3)
        heading.adjustsFontForContentSizeCategory = true
        heading.textColor = .white
        heading.accessibilityTraits = .header
        let views = goods.map { card in
            let view = old[card.id] ?? StoreCardView()
            view.show(card)
            view.onTap = { [weak self] in self?.tapped(card.id) }
            cards[card.id] = view
            return view
        }
        let column = UIStackView(arrangedSubviews: [heading] + views)
        column.axis = .vertical
        column.spacing = 12
        return column
    }

    private func tapped(_ id: String) {
        guard let card = cards[id]?.card else { return }
        switch card.goods {
        case .offer(let offer): onWish?(.offer(offer))
        case .app(let app): onWish?(.app(app))
        }
    }

    /// One column on a phone held upright. Two where there is room, with the ring standing still beside shelves that are longer.
    private func arrange() {
        let wanted = [passes, shelves.arrangedSubviews.isEmpty ? nil : shelves].compactMap { $0 }
        if columns.arrangedSubviews != wanted {
            columns.arrangedSubviews.forEach { $0.removeFromSuperview() }
            wanted.forEach(columns.addArrangedSubview)
        }
        let isSplit = isWide && wanted.count == 2
        columns.axis = isSplit ? .horizontal : .vertical
        columns.distribution = isSplit ? .fillEqually : .fill
        columns.alignment = isSplit ? .top : .fill
        let room = scroller.bounds.width - Self.margin * 2
        width.constant = max(0, min(room, isSplit ? Self.column * 2 + Self.gap : Self.column))
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let isNew = scroller.frame.size != bounds.size
        scroller.frame = bounds
        veil()
        let wide = bounds.width - safeAreaInsets.left - safeAreaInsets.right >= Self.wide
        if isNew || wide != isWide {
            isWide = wide
            arrange()
        }
        passes?.fit(in: bounds.size, isBeside: isWide)
        scroller.layoutIfNeeded()
        look()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        scroller.contentInset = UIEdgeInsets(top: 8, left: 0, bottom: safeAreaInsets.bottom + 24, right: 0)
        scroller.verticalScrollIndicatorInsets.bottom = safeAreaInsets.bottom
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        veil()
        look()
    }

    /// Lets what goes up under the header fade instead of being cut. At rest there is no mask, so the ring is drawn straight to the screen.
    private func veil() {
        let isUnder = scroller.contentOffset.y > -scroller.contentInset.top + 1
        guard isUnder else {
            layer.mask = nil
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.colors = [UIColor.clear.cgColor, UIColor.black.cgColor]
        fade.frame = bounds
        fade.endPoint = CGPoint(x: 0.5, y: bounds.height > 0 ? Self.veil / bounds.height : 0)
        fade.startPoint = CGPoint(x: 0.5, y: 0)
        if layer.mask !== fade { layer.mask = fade }
        CATransaction.commit()
    }

    /// Rests the ring once it is scrolled away, and tells of each card the first time most of it is in sight.
    private func look() {
        guard window != nil else { return }
        let sight = CGRect(origin: scroller.contentOffset, size: scroller.bounds.size)
        if let ring = passes?.ring {
            ring.isOutOfSight = !sight.intersects(ring.convert(ring.bounds, to: scroller))
        }
        for (id, view) in cards where !seen.contains(id) {
            let frame = view.convert(view.bounds, to: scroller)
            guard frame.height > 0, sight.intersection(frame).height > frame.height * 0.6, let card = view.card else { continue }
            seen.insert(id)
            onSeen?(card)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }
}

/// Scrolls also when the finger comes down on a card or a button, which a scroll view leaves to them otherwise.
private final class StoreScroller: UIScrollView {
    override func touchesShouldCancel(in view: UIView) -> Bool { true }
}

/// The store's letters: the portal's rounded ones, growing with the reader's own text size.
enum StoreFont {
    static func rounded(_ size: CGFloat, _ weight: UIFont.Weight, _ style: UIFont.TextStyle) -> UIFont {
        UIFontMetrics(forTextStyle: style).scaledFont(for: PortalFont.rounded(size, weight))
    }

    @MainActor
    static func label(_ size: CGFloat, _ weight: UIFont.Weight, _ style: UIFont.TextStyle, white: CGFloat = 1, in label: UILabel = UILabel()) -> UILabel {
        label.font = rounded(size, weight, style)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = UIColor(white: 1, alpha: white)
        label.numberOfLines = 0
        return label
    }
}

/// The owner's ring with what it says in words, the apps a friend can earn them, and the button for what comes next.
@MainActor
final class StorePassesView: UIView {
    let ring: (any StoreRing)?
    var onOpen: (() -> Void)?
    var onNext: (() -> Void)?

    private let headline = StoreFont.label(24, .bold, .title2)
    private let note = StoreFont.label(15, .medium, .subheadline, white: 0.62)
    private let body = StoreFont.label(15, .regular, .subheadline, white: 0.74, in: PassBalancedLabel())
    private let rewards = UIStackView()
    private let button = StorePill()
    private var shown: StoreRoom.Passes?
    private var ringHeight: NSLayoutConstraint?

    private static let icon: CGFloat = 34

    init(_ passes: StoreRoom.Passes) {
        if #available(iOS 17.0, *) {
            ring = MidgarRingView(label: "Store ring", look: passes.ring)
        } else {
            ring = nil
        }
        super.init(frame: .zero)
        for label in [headline, note, body] { label.textAlignment = .center }
        headline.accessibilityTraits = .header
        rewards.spacing = 8
        rewards.alignment = .center
        let row = UIStackView(arrangedSubviews: [rewards])
        row.axis = .vertical
        row.alignment = .center
        button.addAction(UIAction { [weak self] _ in self?.onNext?() }, for: .primaryActionTriggered)
        let words = UIStackView(arrangedSubviews: [headline, note, body, row, button])
        words.axis = .vertical
        words.spacing = 6
        words.setCustomSpacing(10, after: note)
        words.setCustomSpacing(16, after: body)
        words.setCustomSpacing(18, after: row)
        words.translatesAutoresizingMaskIntoConstraints = false
        hang()
        addSubview(words)
        let top = ring?.bottomAnchor ?? topAnchor
        NSLayoutConstraint.activate([
            words.topAnchor.constraint(equalTo: top, constant: -4),
            words.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            words.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            words.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func hang() {
        guard let ring else { return }
        ring.translatesAutoresizingMaskIntoConstraints = false
        addSubview(ring)
        let height = ring.heightAnchor.constraint(equalToConstant: 260)
        ringHeight = height
        NSLayoutConstraint.activate([
            ring.topAnchor.constraint(equalTo: topAnchor), ring.leadingAnchor.constraint(equalTo: leadingAnchor), ring.trailingAnchor.constraint(equalTo: trailingAnchor), height
        ])
        ring.turns(under: self)
        let tap = UITapGestureRecognizer(target: self, action: #selector(open))
        addGestureRecognizer(tap)
    }

    @objc private func open() {
        onOpen?()
    }

    func show(_ next: StoreRoom.Passes) {
        guard next != shown else { return }
        ring?.look = next.ring
        headline.text = next.headline
        note.text = next.note
        note.isHidden = next.note == nil
        body.text = next.body
        body.isHidden = next.body.isEmpty
        button.isHidden = next.action == nil
        next.action.map { button.show($0, tint: PortalColor(r: next.ring.own.red, g: next.ring.own.green, b: next.ring.own.blue)) }
        if next.rewards != shown?.rewards {
            rewards.arrangedSubviews.forEach { $0.removeFromSuperview() }
            next.rewards.prefix(7).forEach { rewards.addArrangedSubview(YourMidgarIconView(app: $0, side: Self.icon)) }
            rewards.isHidden = next.rewards.isEmpty
        }
        shown = next
    }

    /// The ring's height: a good part of a phone held upright, less where the shelves lie under a low ceiling.
    func fit(in room: CGSize, isBeside: Bool) {
        let height = min(320, max(150, room.height * (isBeside ? 0.46 : 0.36))).rounded()
        if ringHeight?.constant != height { ringHeight?.constant = height }
    }
}

/// The ring as the store needs it, so its view can be held on systems that have none.
@MainActor
protocol StoreRing: UIView {
    var look: MidgarRingLook { get set }
    var isOutOfSight: Bool { get set }
    func turns(under area: UIView)
}

@available(iOS 17.0, *)
extension MidgarRingView: StoreRing {}
#endif
