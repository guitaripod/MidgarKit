#if canImport(UIKit) && os(iOS)
import MidgarCore
import UIKit

/// The panel of the sidebar: its head, then the content as a list of the system's sidebar kind on the panel's own
/// glass. The head stands still above the list, and at the accessibility text sizes rides at the list's top instead,
/// scrolling away with it, so a head grown with the text never keeps most of the panel from the list. A section with a title folds under it, and which are folded is kept across launches; a lead, a status or an
/// offer is a card; an item that needs a purchase shows a lock; the foot is the app's mark and version.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarPanel: UIView {
    enum Part: Hashable {
        case section(String)
        case footer
    }

    enum Entry: Hashable {
        case heading(String)
        case item(String)
        case footer
    }

    var onSelect: ((MidgarSidebarItem) -> Void)?
    var onLocked: ((MidgarSidebarItem) -> Void)?
    var onHeader: (() -> Void)?
    var onFooter: (() -> Void)?
    var images: ((MidgarSidebarArt) async -> UIImage?)?

    /// Whether the panel is filled with Liquid Glass where the system has it. Render tests turn it off, because a layer
    /// render draws nothing once glass is in the tree.
    static var prefersGlass = true

    private let memory: MidgarSidebarMemory
    private let purchaseName: String?
    private let glass: UIVisualEffectView
    private let header = MidgarSidebarHeaderButton()
    private let headArea = UIView()
    private lazy var headless = headArea.heightAnchor.constraint(equalToConstant: 0)
    private var hasHead = false
    private lazy var list = MidgarSidebarList(frame: .zero, collectionViewLayout: makeLayout())
    private let well = UIView()
    private let fade = CAGradientLayer()
    private var dataSource: UICollectionViewDiffableDataSource<Part, Entry>!
    private var pictures: [MidgarSidebarArt: UIImage] = [:]
    private var asked: Set<MidgarSidebarArt> = []
    private(set) var content = MidgarSidebarContent()
    private var items: [String: MidgarSidebarItem] = [:]

    init(memory: MidgarSidebarMemory, purchaseName: String?) {
        self.memory = memory
        self.purchaseName = purchaseName
        if Self.prefersGlass {
            glass = MidgarGlass.effectView(fallback: .systemChromeMaterial)
        } else {
            glass = UIVisualEffectView(effect: nil)
            glass.backgroundColor = MidgarSidebarStyle.surface
        }
        super.init(frame: .zero)
        build()
        configureDataSource()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// The element VoiceOver lands on when the sidebar opens.
    var firstElement: UIView { header.isHidden ? list : header }

    /// Whether the head rides at the top of the list rather than standing still above it.
    private(set) var headRides = false

    private static let headKind = "MidgarSidebarHead"

    /// A row's highlight as the system's sidebar draws it, kept off the panel's trailing edge.
    static func rowBackground() -> UIBackgroundConfiguration {
        var background = UIBackgroundConfiguration.listSidebarCell()
        if #available(iOS 26.0, *) {
            background.backgroundInsets.trailing = MidgarSidebarStyle.rowHighlightTrailingInset
        }
        return background
    }

    private func build() {
        tintColor = MidgarSidebarStyle.accent
        MidgarGlass.concentricCorners(glass, fallbackRadius: MidgarSidebarStyle.panelRadius, minimum: MidgarSidebarStyle.panelRadius)
        glass.clipsToBounds = true
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)
        if !(MidgarGlass.isAvailable && Self.prefersGlass) {
            let shadow = MidgarSidebarStyle.fallbackShadow
            layer.shadowColor = UIColor.black.cgColor
            layer.shadowOpacity = shadow.opacity
            layer.shadowRadius = shadow.radius
            layer.shadowOffset = shadow.offset
        }

        list.backgroundColor = .clear
        list.delegate = self
        list.alwaysBounceVertical = true
        list.showsVerticalScrollIndicator = false
        list.isPrefetchingEnabled = false
        list.contentInset.top = MidgarSidebarStyle.listTopInset
        list.accessibilityIdentifier = "sidebar.list"
        list.onLayout = { [weak self] in self?.shadeEdges() }

        header.addAction(UIAction { [weak self] _ in
            MidgarHaptics.shared.selection()
            self?.onHeader?()
        }, for: .primaryActionTriggered)

        let content = glass.contentView
        for view in [headArea, well] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        list.translatesAutoresizingMaskIntoConstraints = false
        well.addSubview(list)
        well.layer.mask = fade
        let safe = content.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: topAnchor),
            glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: trailingAnchor),

            headArea.topAnchor.constraint(equalTo: safe.topAnchor, constant: MidgarSidebarStyle.headerTop),
            headArea.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            headArea.trailingAnchor.constraint(equalTo: safe.trailingAnchor),

            well.topAnchor.constraint(equalTo: headArea.bottomAnchor),
            well.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            well.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            well.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            list.topAnchor.constraint(equalTo: well.topAnchor),
            list.leadingAnchor.constraint(equalTo: well.leadingAnchor),
            list.trailingAnchor.constraint(equalTo: well.trailingAnchor),
            list.bottomAnchor.constraint(equalTo: well.bottomAnchor),
        ])
        hold(header, in: headArea)
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (panel: MidgarSidebarPanel, _: UITraitCollection) in
            panel.placeHead()
        }
    }

    /// Stands the head still above the list, or, at the accessibility text sizes, lets it ride at the list's top.
    private func placeHead() {
        let rides = hasHead && traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        header.isHidden = !hasHead
        headless.isActive = !hasHead || rides
        guard rides != headRides else { return }
        headRides = rides
        if rides {
            header.removeFromSuperview()
        } else {
            hold(header, in: headArea)
        }
        guard let layout = list.collectionViewLayout as? UICollectionViewCompositionalLayout else { return }
        let configuration = UICollectionViewCompositionalLayoutConfiguration()
        configuration.boundarySupplementaryItems = rides ? [Self.headSlot()] : []
        layout.configuration = configuration
    }

    /// The slot at the top of the list the head rides in, as tall as the head needs.
    private static func headSlot() -> NSCollectionLayoutBoundarySupplementaryItem {
        let size = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .estimated(MidgarSidebarStyle.avatarDiameter * 4))
        return NSCollectionLayoutBoundarySupplementaryItem(layoutSize: size, elementKind: headKind, alignment: .top)
    }

    /// Puts `head` in `place`, the glass's head area or the list's head slot, edge to edge.
    private func hold(_ head: UIView, in place: UIView) {
        guard head.superview !== place else { return }
        head.translatesAutoresizingMaskIntoConstraints = false
        place.addSubview(head)
        let bottom = head.bottomAnchor.constraint(equalTo: place.bottomAnchor)
        bottom.priority = .init(999)
        NSLayoutConstraint.activate([
            head.topAnchor.constraint(equalTo: place.topAnchor),
            bottom,
            head.leadingAnchor.constraint(equalTo: place.leadingAnchor),
            head.trailingAnchor.constraint(equalTo: place.trailingAnchor),
        ])
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !(MidgarGlass.isAvailable && Self.prefersGlass) else { return }
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: MidgarSidebarStyle.panelRadius).cgPath
    }

    /// Fades the list where rows pass under the head and past the foot, each edge only as far as there is more to
    /// scroll to that way, so a list at rest at its top shows its first card whole.
    private func shadeEdges() {
        let height = max(list.bounds.height, 1)
        let reach = MidgarSidebarStyle.edgeFade
        let above = list.contentOffset.y + list.adjustedContentInset.top
        let below = list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height - list.contentOffset.y
        let share = min(reach / height, 0.5)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.frame = CGRect(origin: .zero, size: list.bounds.size)
        fade.colors = [Self.edge(above), UIColor.black.cgColor, UIColor.black.cgColor, Self.edge(below)]
        fade.locations = [0, NSNumber(value: Double(share)), NSNumber(value: Double(1 - share)), 1]
        CATransaction.commit()
    }

    /// How much of a row still shows at an edge with `room` points more to scroll past it.
    private static func edge(_ room: CGFloat) -> CGColor {
        UIColor.black.withAlphaComponent(1 - min(max(room / MidgarSidebarStyle.edgeFade, 0), 1)).cgColor
    }

    /// Every section is a list of the system's sidebar kind on the panel's own glass; a section without a title and the
    /// foot have no heading.
    private func makeLayout() -> UICollectionViewLayout {
        UICollectionViewCompositionalLayout { [weak self] index, environment in
            var configuration = UICollectionLayoutListConfiguration(appearance: .sidebar)
            configuration.backgroundColor = .clear
            configuration.showsSeparators = false
            configuration.headerMode = .none
            if case .section(let id) = self?.dataSource?.sectionIdentifier(for: index),
               self?.content.sections.first(where: { $0.id == id })?.title != nil {
                configuration.headerMode = .firstItemInSection
            }
            return NSCollectionLayoutSection.list(using: configuration, layoutEnvironment: environment)
        }
    }

    private func configureDataSource() {
        let heading = UICollectionView.CellRegistration<UICollectionViewListCell, String> { [weak self] cell, _, id in
            var content = UIListContentConfiguration.sidebarHeader()
            content.text = self?.content.sections.first { $0.id == id }?.title
            cell.contentConfiguration = content
            cell.accessories = [.outlineDisclosure(options: UICellAccessory.OutlineDisclosureOptions(style: .header))]
            cell.accessibilityIdentifier = "sidebar.section.\(id)"
            cell.accessibilityTraits = [.header, .button]
            if #available(iOS 18.0, *) {
                cell.accessibilityExpandedStatusBlock = { [weak self] in
                    self?.isFolded(id) == true ? .collapsed : .expanded
                }
            }
        }
        let row = UICollectionView.CellRegistration<UICollectionViewListCell, String> { [weak self] cell, _, id in self?.draw(cell, id) }
        let lead = UICollectionView.CellRegistration<MidgarSidebarLeadCell, String> { [weak self] cell, _, id in self?.draw(cell, id) }
        let status = UICollectionView.CellRegistration<MidgarSidebarStatusCell, String> { [weak self] cell, _, id in self?.draw(cell, id) }
        let offer = UICollectionView.CellRegistration<MidgarSidebarOfferCell, String> { [weak self] cell, _, id in self?.draw(cell, id) }
        let footer = UICollectionView.CellRegistration<MidgarSidebarFooterCell, Entry> { [weak self] cell, _, _ in
            guard let self, let footer = content.footer else { return }
            cell.show(footer, images: images)
        }
        let headSlot = UICollectionView.SupplementaryRegistration<UICollectionReusableView>(elementKind: Self.headKind) { [weak self] slot, _, _ in
            guard let self, headRides else { return }
            hold(header, in: slot)
        }
        dataSource = UICollectionViewDiffableDataSource(collectionView: list) { [weak self] collectionView, indexPath, entry in
            switch entry {
            case .heading(let id):
                return collectionView.dequeueConfiguredReusableCell(using: heading, for: indexPath, item: id)
            case .item(let id):
                switch self?.items[id]?.kind {
                case .lead: return collectionView.dequeueConfiguredReusableCell(using: lead, for: indexPath, item: id)
                case .status: return collectionView.dequeueConfiguredReusableCell(using: status, for: indexPath, item: id)
                case .offer: return collectionView.dequeueConfiguredReusableCell(using: offer, for: indexPath, item: id)
                case .row, nil: return collectionView.dequeueConfiguredReusableCell(using: row, for: indexPath, item: id)
                }
            case .footer:
                return collectionView.dequeueConfiguredReusableCell(using: footer, for: indexPath, item: entry)
            }
        }
        dataSource.supplementaryViewProvider = { collectionView, _, indexPath in
            collectionView.dequeueConfiguredReusableSupplementary(using: headSlot, for: indexPath)
        }
        dataSource.sectionSnapshotHandlers.willCollapseItem = { [weak self] entry in self?.keep(entry, folded: true) }
        dataSource.sectionSnapshotHandlers.willExpandItem = { [weak self] entry in self?.keep(entry, folded: false) }
    }

    /// Draws the cell of item `id` from the content as it is now: a card for a lead, a status or an offer, a row of the
    /// system's sidebar for everything else, with a lock where the item needs a purchase.
    private func draw(_ cell: UICollectionViewCell, _ id: String) {
        cell.accessibilityIdentifier = "sidebar.\(id)"
        guard let item = items[id] else { return }
        let locked = item.access.isLocked ? lockedLabel(item.title) : nil
        switch (cell, item.kind) {
        case (let cell as MidgarSidebarLeadCell, .lead(let lead)):
            cell.show(lead, lockedLabel: locked, images: images)
        case (let cell as MidgarSidebarStatusCell, .status(let status)):
            cell.show(status, lockedLabel: locked)
        case (let cell as MidgarSidebarOfferCell, .offer(let offer)):
            cell.show(offer, lockedLabel: locked)
        case (let cell as UICollectionViewListCell, .row(let row)):
            var content = UIListContentConfiguration.sidebarCell()
            content.text = row.title
            content.image = image(of: row)
            if row.art != nil {
                let standard = UIListContentConfiguration.ImageProperties.standardDimension
                content.imageProperties.maximumSize = CGSize(width: MidgarSidebarStyle.rowArtSide, height: MidgarSidebarStyle.rowArtSide)
                content.imageProperties.reservedLayoutSize = CGSize(width: standard, height: standard)
                content.imageProperties.cornerRadius = MidgarSidebarStyle.rowArtRadius
            }
            cell.contentConfiguration = content
            cell.backgroundConfiguration = Self.rowBackground()
            cell.accessories = (row.badge.map { [.label(text: $0)] } ?? []) + (locked == nil ? [] : [Self.lock()])
            cell.accessibilityLabel = locked ?? row.spokenLabel ?? row.title
            cell.accessibilityValue = row.badge
            cell.accessibilityUserInputLabels = [row.title]
        default:
            break
        }
    }

    /// The row's picture once it has arrived, or its symbol: the first draw of a row with art asks for the picture,
    /// once, and the rows wearing it are drawn again when it comes.
    private func image(of row: MidgarSidebarRow) -> UIImage? {
        guard let art = row.art else { return UIImage(systemName: row.symbol) }
        if let picture = pictures[art] { return picture }
        if let images, asked.insert(art).inserted {
            Task { [weak self] in
                guard let picture = await images(art), let self, asked.contains(art) else { return }
                pictures[art] = picture
                redraw(items.values.filter { if case .row(let row) = $0.kind { row.art == art } else { false } }.map(\.id))
            }
        }
        return UIImage(systemName: row.symbol)
    }

    /// Forgets the pictures of rows no longer listed, so a picture that changed under its key is asked for again.
    private func keepPictures(of content: MidgarSidebarContent) {
        let listed = Set(content.sections.flatMap(\.items).compactMap { item -> MidgarSidebarArt? in
            if case .row(let row) = item.kind { row.art } else { nil }
        })
        pictures = pictures.filter { listed.contains($0.key) }
        asked.formIntersection(listed)
    }

    private func lockedLabel(_ title: String) -> String {
        purchaseName.map { MidgarUIStrings.locked(title, with: $0) } ?? MidgarUIStrings.locked(title)
    }

    /// The small lock at the end of a row that needs a purchase.
    static func lock() -> UICellAccessory {
        .customView(configuration: .init(customView: MidgarSidebarLockMark(), placement: .trailing(displayed: .always)))
    }

    /// Shows `content` under its head, with the item `standing` marked as where the person is. Content already showing
    /// is left as it is, folds and scroll position with it; an item that stays but shows something else is drawn again.
    func show(_ content: MidgarSidebarContent, standingOn standing: String?) {
        hasHead = content.header != nil
        placeHead()
        content.header.map { header.show($0, images: images) }
        defer { stand(on: standing) }
        guard content != self.content else { return }
        let redrawn = content.redrawn(since: self.content)
        let sameStructure = content.structure == self.content.structure && (content.footer == nil) == (self.content.footer == nil)
        let footerChanged = content.footer != self.content.footer
        self.content = content
        items = content.itemsByID
        keepPictures(of: content)
        if !sameStructure { applySnapshots() }
        redraw(redrawn)
        if footerChanged, sameStructure, let indexPath = dataSource.indexPath(for: .footer), let cell = list.cellForItem(at: indexPath) as? MidgarSidebarFooterCell,
           let footer = content.footer {
            cell.show(footer, images: images)
        }
    }

    /// Marks the item `id` as where the person is, and no item when the sidebar has none for it.
    func stand(on id: String?) {
        let standing = id.flatMap { dataSource.indexPath(for: .item($0)) }
        for selected in list.indexPathsForSelectedItems ?? [] where selected != standing {
            list.deselectItem(at: selected, animated: false)
        }
        if let standing { list.selectItem(at: standing, animated: false, scrollPosition: []) }
    }

    /// Goes where `item` goes, as a tap on it does: a locked item to the purchase screen instead.
    func follow(_ item: MidgarSidebarItem) {
        item.access.isLocked ? onLocked?(item) : onSelect?(item)
    }

    private func applySnapshots() {
        var parts = NSDiffableDataSourceSnapshot<Part, Entry>()
        var seenSections = Set<String>()
        let sections = content.sections.filter { seenSections.insert($0.id).inserted }
        parts.appendSections(sections.map { .section($0.id) } + (content.footer == nil ? [] : [.footer]))
        if content.footer != nil { parts.appendItems([.footer], toSection: .footer) }
        dataSource.apply(parts, animatingDifferences: false)
        let folded = memory.folded
        var seenItems = Set<String>()
        for section in sections {
            var snapshot = NSDiffableDataSourceSectionSnapshot<Entry>()
            let entries = section.items.filter { seenItems.insert($0.id).inserted }.map { Entry.item($0.id) }
            if section.title == nil {
                snapshot.append(entries)
            } else {
                let heading = Entry.heading(section.id)
                snapshot.append([heading])
                snapshot.append(entries, to: heading)
                if !folded.contains(section.id) { snapshot.expand([heading]) }
            }
            dataSource.apply(snapshot, to: .section(section.id), animatingDifferences: false)
        }
        if seenItems.count != content.sections.reduce(0, { $0 + $1.items.count }) {
            MidgarLog.error("Sidebar: an item id repeats, so only its first item is listed", category: .ui)
        }
    }

    /// Draws again the cells on screen of items that kept their place and changed what they show. The list makes no
    /// cell ahead of showing it, so an item out of sight is drawn from the new content when it comes in.
    private func redraw(_ ids: [String]) {
        for id in ids {
            guard let indexPath = dataSource.indexPath(for: .item(id)), let cell = list.cellForItem(at: indexPath) else { continue }
            draw(cell, id)
        }
    }

    /// Whether the section `id` shows only its heading.
    func isFolded(_ id: String) -> Bool {
        let heading = Entry.heading(id)
        let snapshot = dataSource.snapshot(for: .section(id))
        return snapshot.contains(heading) && !snapshot.isExpanded(heading)
    }

    private func keep(_ entry: Entry, folded: Bool) {
        guard case .heading(let id) = entry else { return }
        memory.set(id, folded: folded)
        MidgarHaptics.shared.selection()
    }

    #if DEBUG
    /// Scrolls the list to its end. A launch slowed for a recording (`MidgarFilmPace`) animates the way there itself,
    /// because a scroll view's own animation keeps life speed inside a slowed window, and eases out as a flick does.
    func debugScrollToEnd(animated: Bool = true) {
        let end = measuredEnd()
        guard animated else {
            list.contentOffset = end
            list.layoutIfNeeded()
            return
        }
        guard MidgarFilmPace.isSlowed else { return list.setContentOffset(end, animated: true) }
        UIView.animate(withDuration: 0.6, delay: 0, options: .curveEaseOut) { self.list.contentOffset = end }
    }

    /// The offset of the list's true end. Rows below the fold are sized by estimate until they are laid out, so the end
    /// is walked to, row by row, until it stops moving, and the list is put back where it was.
    private func measuredEnd() -> CGPoint {
        let start = list.contentOffset
        var end = start
        for _ in 0..<12 {
            list.layoutIfNeeded()
            let next = CGPoint(x: 0, y: max(-list.adjustedContentInset.top, list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height))
            if next == end { break }
            end = next
            list.contentOffset = end
        }
        list.contentOffset = start
        list.layoutIfNeeded()
        return end
    }
    #endif
}

/// The panel's list, which says when it has laid itself out: on every frame of a scroll, and whenever a fold or new
/// content changes how tall it is.
@available(iOS 17.0, *)
final class MidgarSidebarList: UICollectionView {
    var onLayout: (() -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout?()
    }
}

@available(iOS 17.0, *)
extension MidgarSidebarPanel: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        switch dataSource.itemIdentifier(for: indexPath) {
        case .item, .footer: true
        case .heading, nil: false
        }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        switch dataSource.itemIdentifier(for: indexPath) {
        case .item(let id):
            guard let item = items[id] else { return }
            MidgarHaptics.shared.selection()
            follow(item)
        case .footer:
            MidgarHaptics.shared.selection()
            onFooter?()
        case .heading, nil:
            break
        }
    }
}
#endif
