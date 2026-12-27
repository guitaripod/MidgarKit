#if os(iOS)
import MidgarCore
import MidgarMedia
import MidgarUI
import UIKit

/// The strip under a stage: everything on its way, then everything that was made, newest first. The one on the stage has
/// a ring round it.
public final class MediaShelfView: UIView {
    public var onPick: ((String) -> Void)?
    /// Takes back one that is out, which VoiceOver offers beside a tile and the menu names.
    public var onStop: ((String) -> Void)?
    /// What a long press offers, for a tile that is over.
    public var menu: ((String) -> UIMenu?)?
    /// A tile's small picture. It is asked for as the tile comes on the screen and handed over whenever it is there.
    public var picture: ((String, @escaping @MainActor (UIImage?) -> Void) -> Void)?
    /// What a tile gives when it is dragged to another app. Without somebody to ask, tiles stay where they are.
    public var drag: ((String) -> NSItemProvider?)?
    /// What it is drawn in, asked for again whenever the theme changes.
    public private(set) var look: MediaStageLook
    private let makeLook: () -> MediaStageLook

    /// Runs down an edge rather than along the foot, for a window with no height to give.
    public var isUpright = false {
        didSet {
            guard isUpright != oldValue else { return }
            layout.scrollDirection = isUpright ? .vertical : .horizontal
            stand()
            grid.alwaysBounceHorizontal = !isUpright
            grid.alwaysBounceVertical = isUpright
            layout.invalidateLayout()
        }
    }

    private enum Section { case all }
    private let grid: UICollectionView
    private let layout = UICollectionViewFlowLayout()
    private var source: UICollectionViewDiffableDataSource<Section, String>!
    private var items: [String: MediaShelfItem] = [:]
    private var order: [String] = []
    private var picked: String?

    public static let side: CGFloat = 64
    private static let gap: CGFloat = 8
    public static let height: CGFloat = side + 8

    public init(look: @autoclosure @escaping () -> MediaStageLook) {
        makeLook = look
        self.look = look()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: Self.side, height: Self.side)
        layout.minimumLineSpacing = Self.gap
        layout.minimumInteritemSpacing = Self.gap
        layout.sectionInset = Self.edges(false)
        grid = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: .zero)
        grid.backgroundColor = .clear
        grid.showsHorizontalScrollIndicator = false
        grid.showsVerticalScrollIndicator = false
        grid.alwaysBounceHorizontal = true
        grid.delegate = self
        grid.dragDelegate = self
        grid.contentInsetAdjustmentBehavior = .never
        grid.clipsToBounds = false
        grid.accessibilityLabel = MediaWords.shelf
        grid.frame = bounds
        grid.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(grid)
        let tile = UICollectionView.CellRegistration<MediaShelfCell, String> { [weak self] cell, _, id in self?.fill(cell, id) }
        source = UICollectionViewDiffableDataSource(collectionView: grid) { grid, path, id in
            grid.dequeueConfiguredReusableCell(using: tile, for: path, item: id)
        }
        source.apply(NSDiffableDataSourceSnapshot<Section, String>(), animatingDifferences: false)
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: MidgarTheme.didChange, object: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not available") }

    /// From this width on a few tiles stand in the middle, under a picture and a composer that do.
    private static let wide: CGFloat = 600

    public override func layoutSubviews() {
        super.layoutSubviews()
        stand()
    }

    /// Where the first tile stands: at the edge, or so far in that a few of them are centred in a wide window.
    private func stand() {
        var edges = Self.edges(isUpright)
        if !isUpright, bounds.width >= Self.wide {
            let taken = CGFloat(order.count) * (Self.side + Self.gap) - Self.gap
            let side = max(edges.left, ((bounds.width - taken) / 2).rounded())
            (edges.left, edges.right) = (side, side)
        }
        if layout.sectionInset != edges { layout.sectionInset = edges }
    }

    private static func edges(_ isUpright: Bool) -> UIEdgeInsets {
        isUpright ? UIEdgeInsets(top: 8, left: 4, bottom: 8, right: 4) : UIEdgeInsets(top: 4, left: 16, bottom: 4, right: 16)
    }

    public override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: Self.height) }

    @objc private func themeChanged() {
        look = makeLook()
        repaint()
    }

    private func repaint() {
        for case let cell as MediaShelfCell in grid.visibleCells { cell.paint(look) }
    }

    /// Shows these tiles with `picked` on the stage. A tile that only got further is repainted where it is.
    public func show(_ next: [MediaShelfItem], picked: String?) {
        let changed = next.filter { items[$0.id] != nil && items[$0.id] != $0 }
        let hasMoved = self.picked != picked
        items = Dictionary(next.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.picked = picked
        let ids = next.map(\.id).reduce(into: [String]()) { ids, id in if ids.last != id { ids.append(id) } }
        if ids != order {
            order = ids
            stand()
            var snapshot = NSDiffableDataSourceSnapshot<Section, String>()
            snapshot.appendSections([.all])
            snapshot.appendItems(ids)
            source.apply(snapshot, animatingDifferences: window != nil && !UIAccessibility.isReduceMotionEnabled)
        }
        for item in changed { tile(item.id)?.show(item, isPicked: item.id == picked, look: look) }
        guard hasMoved else { return }
        for case let cell as MediaShelfCell in grid.visibleCells { cell.isPicked = cell.id == picked }
        reveal(picked)
    }

    private func tile(_ id: String) -> MediaShelfCell? {
        source.indexPath(for: id).flatMap { grid.cellForItem(at: $0) as? MediaShelfCell }
    }

    /// The tile of `id` as it stands on the screen, for a picture that flies out of it.
    public func tileView(_ id: String) -> UIView? { tile(id)?.contentView }

    /// A tile's picture is another one now.
    public func refresh(_ id: String) {
        guard let cell = tile(id) else { return }
        ask(for: id, in: cell)
    }

    private func reveal(_ id: String?) {
        guard let id, let path = source.indexPath(for: id), !grid.isDragging, grid.bounds.width > 0 else { return }
        grid.scrollToItem(
            at: path, at: isUpright ? .centeredVertically : .centeredHorizontally, animated: window != nil && !UIAccessibility.isReduceMotionEnabled)
    }

    private func fill(_ cell: MediaShelfCell, _ id: String) {
        guard let item = items[id] else { return }
        let isNew = cell.id != id
        cell.show(item, isPicked: id == picked, look: look)
        cell.onStop = { [weak self] in self?.onStop?(id) }
        if isNew { ask(for: id, in: cell) }
    }

    private func ask(for id: String, in cell: MediaShelfCell) {
        cell.picture = nil
        picture?(id) { [weak cell] image in
            guard let cell, cell.id == id else { return }
            cell.picture = image
        }
    }
}

extension MediaShelfView: UICollectionViewDelegate {
    public func collectionView(_ collectionView: UICollectionView, didSelectItemAt path: IndexPath) {
        collectionView.deselectItem(at: path, animated: false)
        guard let id = source.itemIdentifier(for: path) else { return }
        MidgarHaptics.shared.selection()
        onPick?(id)
    }

    public func collectionView(
        _ collectionView: UICollectionView, contextMenuConfigurationForItemsAt paths: [IndexPath], point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let path = paths.first, let id = source.itemIdentifier(for: path), let item = items[id] else { return nil }
        if item.isOut {
            let stop = UIAction(title: MediaWords.stop, image: UIImage(systemName: "stop.circle"), attributes: .destructive) {
                [weak self] _ in self?.onStop?(id)
            }
            return UIContextMenuConfiguration(actionProvider: { _ in UIMenu(children: [stop]) })
        }
        guard let menu = menu?(id) else { return nil }
        return UIContextMenuConfiguration(actionProvider: { _ in menu })
    }
}

extension MediaShelfView: UICollectionViewDragDelegate {
    public func collectionView(
        _ collectionView: UICollectionView, itemsForBeginning session: any UIDragSession, at path: IndexPath
    ) -> [UIDragItem] {
        guard let id = source.itemIdentifier(for: path), items[id]?.state == .done, let provider = drag?(id) else { return [] }
        return [UIDragItem(itemProvider: provider)]
    }
}

/// One tile: a picture, or a ring that fills while there is none.
private final class MediaShelfCell: UICollectionViewCell {
    private(set) var id: String?
    var onStop: (() -> Void)?
    var picture: UIImage? {
        didSet {
            image.image = picture
            badge.isHidden = badge.image == nil || (picture != nil && item?.state == .done && item?.isClip == false)
        }
    }
    var isPicked = false { didSet { if isPicked != oldValue { mark() } } }

    private let image = UIImageView()
    private let badge = UIImageView()
    private let track = CAShapeLayer()
    private let arc = CAShapeLayer()
    private var item: MediaShelfItem?
    private var look: MediaStageLook?
    private static let radius: CGFloat = 14

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.layer.cornerRadius = Self.radius
        contentView.layer.cornerCurve = .continuous
        contentView.clipsToBounds = true
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        badge.contentMode = .center
        badge.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 19, weight: .semibold)
        contentView.addSubview(image)
        contentView.addSubview(badge)
        for ring in [track, arc] {
            ring.fillColor = nil
            ring.lineWidth = 3
            ring.lineCap = .round
            contentView.layer.addSublayer(ring)
        }
        isAccessibilityElement = true
        midgarLiftsOnHover(cornerRadius: Self.radius)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not available") }

    override func prepareForReuse() {
        super.prepareForReuse()
        id = nil
        picture = nil
        onStop = nil
    }

    override var isHighlighted: Bool { didSet { contentView.midgarShowsPress(isHighlighted) } }

    func show(_ item: MediaShelfItem, isPicked: Bool, look: MediaStageLook) {
        self.item = item
        id = item.id
        self.isPicked = isPicked
        let symbol: String?
        switch item.state {
        case .waiting: symbol = "clock"
        case .working: symbol = nil
        case .done: symbol = item.isClip ? "play.fill" : "photo"
        case .failed: symbol = "exclamationmark.triangle.fill"
        case .stopped: symbol = "stop.fill"
        }
        badge.image = symbol.flatMap { UIImage(systemName: $0) }
        badge.isHidden = symbol == nil || (picture != nil && item.state == .done && !item.isClip)
        if case .working(let share) = item.state {
            track.isHidden = false
            arc.isHidden = false
            arc.strokeEnd = CGFloat(max(share ?? 0.08, 0.08))
        } else {
            track.isHidden = true
            arc.isHidden = true
        }
        accessibilityLabel = item.words
        accessibilityValue = MediaWords.state(item.state)
        accessibilityCustomActions = item.isOut
            ? [UIAccessibilityCustomAction(name: MediaWords.stop) { [weak self] _ in
                self?.onStop?()
                return true
            }] : nil
        paint(look)
    }

    func paint(_ look: MediaStageLook) {
        self.look = look
        contentView.backgroundColor = look.surface
        let isBad = item?.state == .failed
        badge.tintColor = picture != nil ? .white : isBad ? look.danger : look.secondaryLabel
        track.strokeColor = look.accent.resolvedColor(with: traitCollection).withAlphaComponent(0.2).cgColor
        arc.strokeColor = look.accent.resolvedColor(with: traitCollection).cgColor
        mark()
    }

    private func mark() {
        contentView.layer.borderWidth = isPicked ? 2.5 : 0.5
        let edge = isPicked ? look?.accent : look?.secondaryLabel.withAlphaComponent(0.25)
        contentView.layer.borderColor = edge?.resolvedColor(with: traitCollection).cgColor
        accessibilityTraits = isPicked ? [.button, .image, .selected] : [.button, .image]
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if let look { paint(look) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        image.frame = contentView.bounds
        badge.frame = contentView.bounds
        let ring = CGRect(x: contentView.bounds.midX - 13, y: contentView.bounds.midY - 13, width: 26, height: 26)
        for layer in [track, arc] {
            layer.frame = ring
            layer.path = UIBezierPath(
                arcCenter: CGPoint(x: 13, y: 13), radius: 13, startAngle: -.pi / 2, endAngle: 1.5 * .pi, clockwise: true).cgPath
        }
    }
}
#endif
