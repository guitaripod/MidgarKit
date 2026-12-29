#if canImport(UIKit) && os(iOS)
import UIKit

/// A shelf: its items' pictures side by side across the panel, each with its title under it, as many as its shape lets
/// stand there. Each picture is a button of its own that VoiceOver reads as one of the shelf's list; the shelf itself is
/// never selected. Places a shelf has no item for stay empty, so every picture on every shelf of a shape is the same size.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarShelfCell: UICollectionViewListCell {
    var onPick: ((MidgarSidebarItem) -> Void)?

    private let line = UIStackView()
    private var tiles: [MidgarSidebarShelfTile] = []
    private var shelf: MidgarSidebarShelf?
    private weak var pictures: MidgarSidebarPictures?
    private var lockedLabel: (String) -> String = { $0 }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundConfiguration = .clear()
        line.axis = .horizontal
        line.alignment = .top
        line.distribution = .fillEqually
        line.spacing = MidgarSidebarStyle.shelfSpacing
        line.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(line)
        let inset = MidgarSidebarStyle.shelfInset
        let margins = contentView.layoutMarginsGuide
        let bottom = line.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -inset.bottom)
        bottom.priority = .defaultHigh
        NSLayoutConstraint.activate([
            line.topAnchor.constraint(equalTo: contentView.topAnchor, constant: inset.top),
            bottom,
            line.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            line.trailingAnchor.constraint(equalTo: margins.trailingAnchor, constant: -MidgarSidebarStyle.rowHighlightTrailingInset),
        ])
        isAccessibilityElement = false
        accessibilityContainerType = .list
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (cell: MidgarSidebarShelfCell, _: UITraitCollection) in
            cell.lay()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// The shape the shelf's pictures share: the first item's, or a cover's while it has none.
    static func shape(of shelf: MidgarSidebarShelf) -> MidgarSidebarArt.Shape {
        shelf.items.lazy.compactMap(\.art?.shape).first ?? .cover
    }

    /// How many places the shelf has across, at the text size now set.
    var columns: Int {
        guard let shelf else { return 0 }
        return MidgarSidebarStyle.shelfColumns(Self.shape(of: shelf), largeText: traitCollection.preferredContentSizeCategory.isAccessibilityCategory)
    }

    func show(_ shelf: MidgarSidebarShelf, pictures: MidgarSidebarPictures?, lockedLabel: @escaping (String) -> String) {
        self.shelf = shelf
        self.pictures = pictures
        self.lockedLabel = lockedLabel
        accessibilityLabel = shelf.title
        lay()
    }

    /// Puts as many places across as the shape and text size allow and an item in each, from the shelf's first.
    private func lay() {
        guard let shelf else { return }
        let shape = Self.shape(of: shelf)
        let columns = columns
        while tiles.count < columns {
            let tile = MidgarSidebarShelfTile()
            tile.addAction(UIAction { [weak self, weak tile] _ in
                guard let item = tile?.item else { return }
                MidgarHaptics.shared.selection()
                self?.onPick?(item)
            }, for: .primaryActionTriggered)
            tiles.append(tile)
            line.addArrangedSubview(tile)
        }
        while tiles.count > columns {
            tiles.removeLast().removeFromSuperview()
        }
        for (index, tile) in tiles.enumerated() {
            let item = index < shelf.items.count ? shelf.items[index] : nil
            let locked = item.flatMap { $0.access.isLocked ? lockedLabel($0.title) : nil }
            tile.show(item, shape: shape, lockedLabel: locked, pictures: pictures)
        }
        accessibilityElements = tiles.filter { $0.item != nil }
    }
}

/// One place on a shelf: the item's picture in the shelf's shape, its symbol on a faint tile until the picture comes,
/// its live mark or lock on a dark disc at the picture's corner, and its title under it across the place's whole width.
/// The picture is made at the place's own size once it is laid out.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarShelfTile: MidgarTapControl {
    private(set) var item: MidgarSidebarItem?

    private let picture = UIImageView()
    private let titleLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.shelfCaption, MidgarSidebarStyle.label, lines: 2)
    private let subtitleLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.cardDetail, MidgarSidebarStyle.secondaryLabel, lines: 1)
    private let live = MidgarSidebarLiveMark(tint: .white)
    private let lock = MidgarSidebarLockMark()
    private let corner = UIView()
    private var aspect: NSLayoutConstraint?
    private var shape = MidgarSidebarArt.Shape.cover
    private var load = MidgarSidebarPictureLoad()
    private var drawnSize: CGSize = .zero
    private var liveView: UIView?
    private var liveArt: MidgarSidebarArt?

    init() {
        super.init(frame: .zero)
        picture.contentMode = .scaleToFill
        picture.translatesAutoresizingMaskIntoConstraints = false
        let caption = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        caption.axis = .vertical
        caption.spacing = 1
        caption.translatesAutoresizingMaskIntoConstraints = false
        corner.backgroundColor = MidgarSidebarStyle.shelfMarkDisc
        corner.layer.cornerRadius = MidgarSidebarStyle.shelfMarkSide / 2
        corner.translatesAutoresizingMaskIntoConstraints = false
        lock.tintColor = .white
        lock.image = UIImage(systemName: "lock.fill", withConfiguration: MidgarSidebarStyle.shelfMark)
        for mark in [live, lock] as [UIView] {
            mark.translatesAutoresizingMaskIntoConstraints = false
            corner.addSubview(mark)
            NSLayoutConstraint.activate([
                mark.centerXAnchor.constraint(equalTo: corner.centerXAnchor),
                mark.centerYAnchor.constraint(equalTo: corner.centerYAnchor),
            ])
        }
        for view in [picture, corner, caption] as [UIView] {
            view.isUserInteractionEnabled = false
            addSubview(view)
        }
        let inset = MidgarSidebarStyle.shelfMarkInset
        NSLayoutConstraint.activate([
            corner.widthAnchor.constraint(equalToConstant: MidgarSidebarStyle.shelfMarkSide),
            corner.heightAnchor.constraint(equalToConstant: MidgarSidebarStyle.shelfMarkSide),
            corner.topAnchor.constraint(equalTo: picture.topAnchor, constant: inset),
            corner.trailingAnchor.constraint(equalTo: picture.trailingAnchor, constant: -inset),
            picture.topAnchor.constraint(equalTo: topAnchor),
            picture.leadingAnchor.constraint(equalTo: leadingAnchor),
            picture.trailingAnchor.constraint(equalTo: trailingAnchor),
            caption.topAnchor.constraint(equalTo: picture.bottomAnchor, constant: MidgarSidebarStyle.shelfCaptionGap),
            caption.leadingAnchor.constraint(equalTo: leadingAnchor),
            caption.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            caption.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        midgarLiftsOnHover(cornerRadius: MidgarSidebarStyle.cardRadius)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isHighlighted: Bool {
        didSet { midgarShowsPress(isHighlighted) }
    }

    /// Shows `item`, a row, in the shelf's `shape`; nil leaves the place empty and out of VoiceOver's way.
    func show(_ item: MidgarSidebarItem?, shape: MidgarSidebarArt.Shape, lockedLabel: String?, pictures: MidgarSidebarPictures?) {
        self.item = item
        if shape != self.shape || aspect == nil {
            self.shape = shape
            aspect?.isActive = false
            aspect = picture.heightAnchor.constraint(equalTo: picture.widthAnchor, multiplier: 1 / CGFloat(shape.aspect))
            aspect?.isActive = true
            drawnSize = .zero
        }
        guard let item, case .row(let row) = item.kind else {
            alpha = 0
            isEnabled = false
            isAccessibilityElement = false
            load.show(nil, from: nil) { [weak self] _ in self?.picture.image = nil }
            standLive(nil, pictures: nil)
            return
        }
        alpha = 1
        isEnabled = true
        isAccessibilityElement = true
        titleLabel.text = row.title
        titleLabel.font = MidgarSidebarStyle.shelfCaption
        titleLabel.numberOfLines = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 0 : 2
        subtitleLabel.text = row.subtitle
        subtitleLabel.isHidden = row.subtitle == nil
        lock.isHidden = lockedLabel == nil
        live.isHidden = !row.isLive || !lock.isHidden
        corner.isHidden = live.isHidden && lock.isHidden
        accessibilityIdentifier = "sidebar.\(item.id)"
        accessibilityLabel = lockedLabel ?? row.spokenLabel ?? row.title
        let value = [row.subtitle, row.badge, row.isLive ? MidgarUIStrings.active : nil].compactMap { $0 }.joined(separator: ", ")
        accessibilityValue = value.isEmpty ? nil : value
        accessibilityUserInputLabels = [row.title]
        self.pictures = pictures
        standLive(row.art, pictures: pictures)
        drawnSize = .zero
        setNeedsLayout()
    }

    /// Puts the app's moving picture for `art` in the place, under its rounded corners, or takes the one there away
    /// when the place shows other art or none; the still picture stays behind it, out of sight.
    private func standLive(_ art: MidgarSidebarArt?, pictures: MidgarSidebarPictures?) {
        guard art != liveArt || (art != nil && liveView == nil && pictures?.live != nil) else { return }
        liveView?.removeFromSuperview()
        liveView = nil
        liveArt = art
        picture.alpha = 1
        guard let art, let view = pictures?.live?(art) else { return }
        view.translatesAutoresizingMaskIntoConstraints = false
        view.isUserInteractionEnabled = false
        view.clipsToBounds = true
        view.layer.cornerCurve = .continuous
        insertSubview(view, aboveSubview: picture)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: picture.topAnchor),
            view.leadingAnchor.constraint(equalTo: picture.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: picture.trailingAnchor),
            view.bottomAnchor.constraint(equalTo: picture.bottomAnchor),
        ])
        liveView = view
        picture.alpha = 0
        setNeedsLayout()
    }

    private weak var pictures: MidgarSidebarPictures?

    /// Sets the title as much smaller as its longest word needs to stand whole on a line, down to three quarters of the
    /// caption's size, so a narrow place never breaks a word in two. Each size is measured, because the system font sets
    /// its letters wider apart as it shrinks.
    private func fitCaption(into width: CGFloat) {
        let font = MidgarSidebarStyle.shelfCaption
        let words = (titleLabel.text ?? "").split(whereSeparator: \.isWhitespace).map(String.init)
        titleLabel.font = stride(from: 1, through: 0.75, by: -0.05).lazy.map { font.withSize(font.pointSize * $0) }.first { font in
            words.allSatisfy { ($0 as NSString).size(withAttributes: [.font: font]).width.rounded(.up) < width }
        } ?? font.withSize(font.pointSize * 0.75)
    }

    /// Makes the picture for the place's size once it is known, and again only when the size changes.
    override func layoutSubviews() {
        super.layoutSubviews()
        let size = CGSize(width: picture.bounds.width.rounded(), height: picture.bounds.height.rounded())
        guard size.width > 0, size.height > 0, size != drawnSize, let item, case .row(let row) = item.kind else { return }
        drawnSize = size
        fitCaption(into: size.width)
        let radius = MidgarSidebarStyle.artRadius(shape, side: min(size.width, size.height))
        liveView?.layer.cornerRadius = radius
        let placeholder = MidgarSidebarMarks.placeholder(row.symbol, size: size, radius: radius, traits: traitCollection)
        let slot = row.art.map { MidgarSidebarPictures.Slot(art: $0, size: size, radius: radius, scale: traitCollection.displayScale) }
        load.show(slot, from: pictures) { [weak self] image in
            self?.picture.image = image ?? placeholder
        }
        if slot == nil { picture.image = placeholder }
    }
}
#endif
