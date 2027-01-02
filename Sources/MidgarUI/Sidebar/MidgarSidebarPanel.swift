#if canImport(UIKit) && os(iOS)
import MidgarCore
import MidgarStage
import UIKit

/// The panel of the sidebar: its head, then the content as a list of the system's sidebar kind on the panel's own
/// glass. The head stands still above the list, and at the accessibility text sizes rides at the list's top instead,
/// scrolling away with it, so a head grown with the text never keeps most of the panel from the list. A section with a title folds under it, and which are folded is kept across launches; a lead, a status or an
/// offer is a card; the premium tier is fused into the panel's top, the paywall's stage running behind the head and
/// folding into it as the list scrolls, and a tier already owned glows at the panel's floor; an item that needs a
/// purchase shows a lock; the list ends in the app's mark and version, and a standing card stays at the panel's foot with
/// the list going on behind it.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarPanel: UIView {
    enum Part: Hashable {
        case crown
        case section(String)
        case footer
    }

    enum Entry: Hashable {
        case heading(String)
        case item(String)
        case footer
    }

    /// What the panel is filled with.
    enum Ground {
        /// Glass of its own, floating over the app.
        case glass
        /// Nothing: the column of the split view it stands in is glass already.
        case column
    }

    var onSelect: ((MidgarSidebarItem) -> Void)?
    var onLocked: ((MidgarSidebarItem) -> Void)?
    var onHeader: (() -> Void)?
    var onFooter: (() -> Void)?
    /// Where the panel's pictures come from: the app, through the sidebar's delegate.
    var images: ((MidgarSidebarArt) async -> UIImage?)? {
        didSet { pictures.source = images }
    }

    /// Where a shelf's moving pictures come from: the app, through the sidebar's delegate.
    var liveViews: ((MidgarSidebarArt) -> UIView?)? {
        didSet { pictures.live = liveViews }
    }

    /// The music a spectrum floor draws: the app, through the sidebar's delegate.
    var floorSound: (() -> MidgarHeroSound?)? {
        get { floor.listen }
        set { floor.listen = newValue }
    }

    /// Every picture the panel shows, made once for its place and kept while listed.
    let pictures = MidgarSidebarPictures()

    /// Whether any of the panel is on screen. Shut, it stays drawn past the edge, and what moves on it holds still.
    var isShowing = false {
        didSet {
            guard isShowing != oldValue else { return }
            for mover in movers.allObjects { (mover as? any MidgarSidebarMover)?.settle() }
            crown.panelShows = isShowing
            floor.panelShows = isShowing
            canopy.panelShows = isShowing
            header.panelShows = isShowing
        }
    }

    private let movers = NSHashTable<AnyObject>.weakObjects()
    private let stages = NSHashTable<MidgarSidebarPremiumCell>.weakObjects()
    private let crown = MidgarSidebarCrown()
    private let floor = MidgarSidebarFloor()
    /// What the app has moving across the panel's top, and the name of it the app was last asked for.
    private let canopy = MidgarSidebarCanopyView()
    private var canopyArt: MidgarSidebarArt?
    /// The standing card over the list's end, which goes on behind it. Its item is taken out of the section that lists it.
    private let foot = MidgarSidebarFoot()
    private var footID: String?
    private var footStands = false
    /// The premium item fused into the top, taken out of the section that lists it.
    private var crownID: String?
    /// The pictures the premium stage hangs, whole, as the app handed them over; kept while the tier lists them.
    private var stagePictures: [MidgarSidebarArt: CGImage] = [:]

    /// Whether the panel is filled with Liquid Glass where the system has it. Render tests turn it off, because a layer
    /// render draws nothing once glass is in the tree.
    static var prefersGlass = true

    private let memory: MidgarSidebarMemory
    private let purchaseName: String?
    private let ground: Ground
    private let glass: UIVisualEffectView
    private let header = MidgarSidebarHeaderButton()
    private let headArea = UIView()
    private lazy var headless = headArea.heightAnchor.constraint(equalToConstant: 0)
    private var hasHead = false
    private lazy var list = MidgarSidebarList(frame: .zero, collectionViewLayout: makeLayout())
    private let well = UIView()
    private let fade = CAGradientLayer()
    private var dataSource: UICollectionViewDiffableDataSource<Part, Entry>!
    private var askedRows: Set<MidgarSidebarPictures.Slot> = []
    private var shaded: (size: CGSize, above: CGFloat, below: CGFloat, lift: CGFloat)?
    private(set) var content = MidgarSidebarContent()
    private var items: [String: MidgarSidebarItem] = [:]

    init(memory: MidgarSidebarMemory, purchaseName: String?, ground: Ground = .glass) {
        self.memory = memory
        self.purchaseName = purchaseName
        self.ground = ground
        if ground == .column {
            glass = UIVisualEffectView(effect: nil)
        } else if Self.prefersGlass {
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

    /// The highlight of a row in `state`. In a column the system would fill the place where the person stands with the
    /// accent, which drowns the row's own colour and, under a light accent, its words, so the column wears the wash the
    /// drawer has.
    private func rowBackground(in state: UICellConfigurationState) -> UIBackgroundConfiguration {
        var background = Self.rowBackground().updated(for: ground == .column ? Self.resting(state) : state)
        if ground == .column, state.isSelected || state.isHighlighted {
            background.backgroundColor = MidgarSidebarStyle.cardBackground(pressed: true)
        }
        return background
    }

    /// `state` with nothing selected or pressed, for a column's rows. A cell left to update its own content would recolour
    /// it for the real state again, white words on the pale wash, so a column's cells do not.
    private static func resting(_ state: UICellConfigurationState) -> UICellConfigurationState {
        UICellConfigurationState(traitCollection: state.traitCollection)
    }

    private func build() {
        tintColor = MidgarSidebarStyle.accent
        if ground == .glass {
            MidgarGlass.concentricCorners(glass, fallbackRadius: MidgarSidebarStyle.panelRadius, minimum: MidgarSidebarStyle.panelRadius)
            glass.clipsToBounds = true
        }
        crown.lightsStatusBar = ground == .glass
        canopy.lightsStatusBar = ground == .glass
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)
        if castsShadow {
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
        list.onLayout = { [weak self] in
            self?.shadeEdges()
            self?.placeCrown()
            self?.placeCanopy()
        }
        crown.cards = { [weak self] premium in await self?.stageCards(premium) ?? [] }
        crown.onFront = { [weak self] id in
            for cell in self?.stages.allObjects ?? [] { cell.turned(to: id) }
        }
        crown.show(nil)
        floor.show(nil)

        header.addAction(UIAction { [weak self] _ in
            MidgarHaptics.shared.selection()
            self?.onHeader?()
        }, for: .primaryActionTriggered)

        let content = glass.contentView
        for view in [floor, crown, canopy, headArea, well, foot] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        list.translatesAutoresizingMaskIntoConstraints = false
        well.addSubview(list)
        well.layer.mask = fade
        foot.isHidden = true
        let safe = content.safeAreaLayoutGuide
        let footLow = foot.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -MidgarSidebarStyle.footMargin)
        footLow.priority = .defaultHigh
        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: topAnchor),
            glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: trailingAnchor),

            crown.topAnchor.constraint(equalTo: content.topAnchor),
            crown.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            crown.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            crown.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            canopy.topAnchor.constraint(equalTo: content.topAnchor),
            canopy.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            canopy.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            canopy.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            floor.topAnchor.constraint(equalTo: content.topAnchor),
            floor.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            floor.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            floor.trailingAnchor.constraint(equalTo: content.trailingAnchor),

            headArea.topAnchor.constraint(equalTo: safe.topAnchor, constant: MidgarSidebarStyle.headerTop),
            headArea.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            headArea.trailingAnchor.constraint(equalTo: safe.trailingAnchor),

            well.topAnchor.constraint(equalTo: headArea.bottomAnchor),
            well.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            well.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            well.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            footLow,
            foot.bottomAnchor.constraint(lessThanOrEqualTo: safe.bottomAnchor),
            foot.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: MidgarSidebarStyle.footMargin),
            foot.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -MidgarSidebarStyle.footMargin),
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

    /// Whether the panel draws a shadow itself: glass casts its own, and a column casts none.
    private var castsShadow: Bool {
        ground == .glass && !(MidgarGlass.isAvailable && Self.prefersGlass)
    }

    /// Stands the head still above the list, or, at the accessibility text sizes, lets it ride at the list's top.
    private func placeHead() {
        let rides = hasHead && traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        header.isHidden = !hasHead
        headless.isActive = !hasHead || rides
        guard rides != headRides else { return }
        headRides = rides
        dressHead()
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
        glass.contentView.layoutIfNeeded()
        clearFoot()
        clearCanopy()
        shadeEdges()
        placeCrown()
        placeCanopy()
        guard castsShadow else { return }
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: MidgarSidebarStyle.panelRadius).cgPath
    }

    /// Lays the crown out around the premium item where the list has it now, listed or scrolled away.
    private func placeCrown() {
        guard let crownID, let indexPath = dataSource?.indexPath(for: .item(crownID)),
              let attributes = list.layoutAttributesForItem(at: indexPath) else { return }
        crown.place(MidgarSidebarCrown.Placement(
            card: list.convert(attributes.frame, to: crown),
            scrolled: list.contentOffset.y + list.adjustedContentInset.top,
            bar: headArea.frame.maxY,
            statusBar: glass.contentView.safeAreaInsets.top
        ))
    }

    private var hasCanopy: Bool { canopy.liveView != nil }

    /// How far below the head the canopy reaches, which the list begins under.
    private var canopyDrop: CGFloat { hasCanopy ? MidgarSidebarCanopyView.drop(in: glass.contentView.bounds.size) : 0 }

    /// Stands the canopy over the list where the list has scrolled to.
    private func placeCanopy() {
        guard hasCanopy else { return }
        let bar = headArea.frame.maxY, height = bar + canopyDrop
        canopy.place(MidgarSidebarCanopyView.Placement(height: height, listTop: height - list.contentOffset.y - list.adjustedContentInset.top, bar: bar))
    }

    /// Has the list begin under the canopy, and keeps one that rests at its top there.
    private func clearCanopy() {
        let inset = MidgarSidebarStyle.listTopInset + canopyDrop
        guard abs(list.contentInset.top - inset) > 0.5 else { return }
        let rests = list.contentOffset.y <= -list.adjustedContentInset.top + 0.5
        list.contentInset.top = inset
        if rests { list.contentOffset.y = -list.adjustedContentInset.top }
    }

    /// The head's words are light where they stand on the crown's or the canopy's dark, and not where they ride in the
    /// list below a canopy.
    private func dressHead() {
        header.overrideUserInterfaceStyle = crownID != nil || (hasCanopy && !headRides) ? .dark : .unspecified
    }

    /// A live mark on the panel, moved only while the panel shows.
    func watch(_ mover: any MidgarSidebarMover) {
        movers.add(mover)
    }

    func forget(_ mover: any MidgarSidebarMover) {
        movers.remove(mover)
    }

    /// Fades the list where rows pass under the head and past the foot, each edge only as far as there is more to
    /// scroll to that way, so a list at rest at its top shows its first card whole. Behind a standing card rows are gone by
    /// the card's lower edge, so they are seen through it and never peek out under it. A scroll lays the list out on every
    /// frame; the mask is touched only on a frame where it changes, which away from the two ends is none.
    private func shadeEdges() {
        let height = max(list.bounds.height, 1)
        let reach = MidgarSidebarStyle.edgeFade
        let above = min(max(list.contentOffset.y + list.adjustedContentInset.top, 0), reach)
        let below = min(max(list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height - list.contentOffset.y, 0), reach)
        let lift = footStands ? max(glass.contentView.bounds.maxY - foot.frame.maxY, 0) : 0
        if let shaded, shaded.size == list.bounds.size, shaded.above == above, shaded.below == below, shaded.lift == lift { return }
        shaded = (list.bounds.size, above, below, lift)
        let share = min(reach / height, 0.5)
        let end = 1 - lift / height
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.frame = CGRect(origin: .zero, size: list.bounds.size)
        fade.colors = [Self.edge(above), UIColor.black.cgColor, UIColor.black.cgColor, Self.edge(below), Self.edge(below)]
        fade.locations = [0, share, max(end - share, share), end, 1].map { NSNumber(value: Double($0)) }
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
            content.textProperties.color = MidgarSidebarStyle.secondaryLabel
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
        let shelf = UICollectionView.CellRegistration<MidgarSidebarShelfCell, String> { [weak self] cell, _, id in self?.draw(cell, id) }
        let premium = UICollectionView.CellRegistration<MidgarSidebarPremiumCell, String> { [weak self] cell, _, id in self?.draw(cell, id) }
        let window = UICollectionView.CellRegistration<MidgarSidebarWindowCell, String> { [weak self] cell, _, id in self?.draw(cell, id) }
        let footer = UICollectionView.CellRegistration<MidgarSidebarFooterCell, Entry> { [weak self] cell, _, _ in
            guard let self, let footer = content.footer else { return }
            cell.show(footer, pictures: pictures)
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
                case .shelf: return collectionView.dequeueConfiguredReusableCell(using: shelf, for: indexPath, item: id)
                case .premium: return collectionView.dequeueConfiguredReusableCell(using: premium, for: indexPath, item: id)
                case .window: return collectionView.dequeueConfiguredReusableCell(using: window, for: indexPath, item: id)
                case .row, .standing, nil: return collectionView.dequeueConfiguredReusableCell(using: row, for: indexPath, item: id)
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

    /// Draws the cell of item `id` from the content as it is now: a card for a lead, a status or an offer, pictures side
    /// by side for a shelf, the app's own view for a window, a row of the system's sidebar for everything else, with a
    /// lock where the item needs a purchase.
    private func draw(_ cell: UICollectionViewCell, _ id: String) {
        cell.accessibilityIdentifier = "sidebar.\(id)"
        guard let item = items[id] else { return }
        let locked = item.access.isLocked ? lockedLabel(item.title) : nil
        switch (cell, item.kind) {
        case (let cell as MidgarSidebarLeadCell, .lead(let lead)):
            cell.show(lead, lockedLabel: locked, pictures: pictures)
        case (let cell as MidgarSidebarStatusCell, .status(let status)):
            cell.show(status, lockedLabel: locked)
        case (let cell as MidgarSidebarOfferCell, .offer(let offer)):
            cell.show(offer, lockedLabel: locked)
        case (let cell as MidgarSidebarPremiumCell, .premium(let premium)):
            stages.add(cell)
            cell.show(premium, front: crown.front, lockedLabel: locked)
        case (let cell as MidgarSidebarShelfCell, .shelf(let shelf)):
            cell.onPick = { [weak self] item in self?.follow(item) }
            cell.show(shelf, pictures: pictures) { [weak self] title in self?.lockedLabel(title) ?? title }
        case (let cell as MidgarSidebarWindowCell, .window(let window)):
            cell.show(window, lockedLabel: locked, pictures: pictures)
        case (let cell as UICollectionViewListCell, .row(let row)):
            cell.automaticallyUpdatesContentConfiguration = ground != .column
            cell.configurationUpdateHandler = { [weak self] cell, state in
                guard let self, let cell = cell as? UICollectionViewListCell else { return }
                cell.contentConfiguration = rowContent(row, state: ground == .column ? Self.resting(state) : state)
                cell.backgroundConfiguration = rowBackground(in: state)
            }
            cell.setNeedsUpdateConfiguration()
            var accessories: [UICellAccessory] = row.badge.map { [.label(text: $0)] } ?? []
            if row.isLive { accessories.append(Self.live(MidgarSidebarStyle.tinted(row.tint))) }
            if locked != nil { accessories.append(Self.lock()) }
            cell.accessories = accessories
            cell.accessibilityLabel = locked ?? row.spokenLabel ?? row.title
            let value = [row.subtitle, row.badge, row.isLive ? MidgarUIStrings.active : nil].compactMap { $0 }.joined(separator: ", ")
            cell.accessibilityValue = value.isEmpty ? nil : value
            cell.accessibilityUserInputLabels = [row.title]
        default:
            break
        }
    }

    /// A row as the system's sidebar draws it in `state`: its symbol in its tint or on a tile of it, or its picture in
    /// its shape, and a second line for a row of media, whose picture is as tall as its two lines. A selected row whose
    /// symbol the system recolours, white on the accent before iOS 26, keeps the system's colour.
    private func rowContent(_ row: MidgarSidebarRow, state: UICellConfigurationState) -> UIListContentConfiguration {
        let base = row.subtitle == nil ? UIListContentConfiguration.sidebarCell() : UIListContentConfiguration.sidebarSubtitleCell()
        var content = base.updated(for: state)
        content.text = row.title
        content.secondaryText = row.subtitle
        if row.subtitle != nil {
            content.textProperties.numberOfLines = 1
            content.secondaryTextProperties.numberOfLines = 1
            if !Self.systemRecolours(base, in: state) { content.secondaryTextProperties.color = MidgarSidebarStyle.secondaryLabel }
        }
        let traits = state.traitCollection
        let standard = UIListContentConfiguration.ImageProperties.standardDimension
        if let art = row.art {
            let media = row.subtitle != nil
            let grow = { (value: CGFloat) in UIFontMetrics(forTextStyle: .body).scaledValue(for: value, compatibleWith: traits).rounded() }
            let size = media
                ? MidgarSidebarStyle.artSize(art.shape, height: grow(MidgarSidebarStyle.mediaArtHeight), widest: grow(MidgarSidebarStyle.mediaArtWidest))
                : MidgarSidebarStyle.artSize(art.shape, height: MidgarSidebarStyle.rowArtSide, widest: MidgarSidebarStyle.rowArtSide)
            let radius = MidgarSidebarStyle.artRadius(art.shape, side: min(size.width, size.height))
            let slot = MidgarSidebarPictures.Slot(art: art, size: size, radius: radius, scale: traits.displayScale)
            content.image = picture(for: slot) ?? MidgarSidebarMarks.placeholder(row.symbol, size: size, radius: radius, traits: traits)
            content.imageProperties.maximumSize = size
            content.imageProperties.reservedLayoutSize = media ? size : CGSize(width: standard, height: standard)
            if media {
                content.directionalLayoutMargins.top = max(content.directionalLayoutMargins.top, MidgarSidebarStyle.mediaRowPadding)
                content.directionalLayoutMargins.bottom = max(content.directionalLayoutMargins.bottom, MidgarSidebarStyle.mediaRowPadding)
            }
            return content
        }
        switch row.symbolStyle {
        case .tile:
            let side = UIFontMetrics(forTextStyle: .body).scaledValue(for: MidgarSidebarStyle.symbolTileSide, compatibleWith: traits).rounded()
            content.image = MidgarSidebarMarks.tile(row.symbol, tint: MidgarSidebarStyle.tinted(row.tint), side: side, traits: traits)
            content.imageProperties.maximumSize = CGSize(width: side, height: side)
            content.imageProperties.reservedLayoutSize = CGSize(width: max(side, 28), height: standard)
        case .plain:
            content.image = UIImage(systemName: row.symbol)
            if let tint = row.tint, !Self.systemRecolours(base, in: state) {
                content.imageProperties.tintColor = tint.uiColor
            }
        }
        return content
    }

    /// Whether the system draws a row's symbol in a colour of its own in `state`, as it does on a selected row's accent.
    private static func systemRecolours(_ base: UIListContentConfiguration, in state: UICellConfigurationState) -> Bool {
        guard state.isSelected || state.isHighlighted else { return false }
        let probe = UIColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1)
        let resting = base.updated(for: Self.resting(state))
        return base.updated(for: state).imageProperties.resolvedTintColor(for: probe) != resting.imageProperties.resolvedTintColor(for: probe)
    }

    /// The picture for a row's `slot` once it is made: the first draw asks for it, once, and the rows wearing its art
    /// are drawn again when it comes. A nil answer lets the next draw of the row ask again.
    private func picture(for slot: MidgarSidebarPictures.Slot) -> UIImage? {
        if let ready = pictures.ready(slot) { return ready }
        guard images != nil, askedRows.insert(slot).inserted else { return nil }
        Task { [weak self] in
            guard let self else { return }
            let image = await pictures.picture(slot)
            guard askedRows.contains(slot) else { return }
            guard image != nil else {
                askedRows.remove(slot)
                return
            }
            redraw(items.values.filter { if case .row(let row) = $0.kind { row.art == slot.art } else { false } }.map(\.id))
        }
        return nil
    }

    /// Forgets the pictures of items no longer listed, so a picture that changed under its key is asked for again.
    private func keepPictures(of content: MidgarSidebarContent) {
        let listed = content.allArt
        pictures.keep(only: listed)
        askedRows = askedRows.filter { listed.contains($0.art) }
        let staged: Set<MidgarSidebarArt> = if case .premium(let premium) = content.crown?.kind { Set(premium.cards.map(\.art)) } else { [] }
        stagePictures = stagePictures.filter { staged.contains($0.key) }
    }

    /// The cards the premium stage hangs: each of its pictures the app hands over, asked for once while it is listed, or
    /// the tier's symbol in its tint while none has come.
    private func stageCards(_ premium: MidgarSidebarPremium) async -> [MidgarHeroCard] {
        var cards: [MidgarHeroCard] = []
        for card in premium.cards {
            if stagePictures[card.art] == nil, let image = await stagePicture(card.art)?.cgImage {
                stagePictures[card.art] = image
            }
            guard let image = stagePictures[card.art] else { continue }
            cards.append(MidgarHeroCard(id: card.art.key, image: image, corner: card.isCutout ? 0 : 0.07, isCutout: card.isCutout))
        }
        if cards.isEmpty, let symbol = MidgarHeroCard.symbol(premium.symbol, color: MidgarSidebarStyle.tinted(premium.tint)) {
            cards.append(symbol)
        }
        return cards
    }

    /// A stage picture from the campaign the tier wears when it is one of the campaign's own, else from the app.
    private func stagePicture(_ art: MidgarSidebarArt) async -> UIImage? {
        guard art.key.hasPrefix(MidgarSidebarOffers.artPrefix) else { return await images?(art) }
        return await MidgarSidebarOffers.picture?(String(art.key.dropFirst(MidgarSidebarOffers.artPrefix.count)))
    }

    /// The panel came to rest open: the crown's hero, if it is in sight, swells once and the
    /// app's icon turns around.
    func cameToRest() {
        crown.welcome()
        turnIcon()
    }

    /// The app's icon at the head turns around once, at most once a minute.
    func turnIcon() {
        header.icon?.welcome()
    }

    private func lockedLabel(_ title: String) -> String {
        purchaseName.map { MidgarUIStrings.locked(title, with: $0) } ?? MidgarUIStrings.locked(title)
    }

    /// The moving mark at the end of a row where something runs now.
    static func live(_ tint: UIColor) -> UICellAccessory {
        .customView(configuration: .init(customView: MidgarSidebarLiveMark(tint: tint), placement: .trailing(displayed: .always)))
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
        content.header.map { header.show($0, pictures: pictures) }
        defer { stand(on: standing) }
        guard content != self.content else { return }
        let redrawn = content.redrawn(since: self.content)
        let crowned = content.crown
        let footed = content.foot
        let sameStructure = content.structure == self.content.structure && (content.footer == nil) == (self.content.footer == nil)
            && crowned?.id == crownID && footed?.id == footID
        let footerChanged = content.footer != self.content.footer
        self.content = content
        items = content.itemsByID
        crownID = crowned?.id
        footID = footed?.id
        plant(footed)
        keepPictures(of: content)
        fuse(crowned)
        if !sameStructure { applySnapshots() }
        redraw(redrawn)
        if footerChanged, sameStructure, let indexPath = dataSource.indexPath(for: .footer), let cell = list.cellForItem(at: indexPath) as? MidgarSidebarFooterCell,
           let footer = content.footer {
            cell.show(footer, pictures: pictures)
        }
    }

    /// Fuses `item`'s tier into the panel's top, the head standing on its dark ground, or, with none, lights the floor
    /// in the tier owned and spreads the canopy, if there are any.
    private func fuse(_ item: MidgarSidebarItem?) {
        let premium: MidgarSidebarPremium? = if case .premium(let premium) = item?.kind { premium } else { nil }
        crown.show(premium)
        floor.show(premium == nil ? content.floor : nil)
        spread(premium == nil ? content.canopy : nil)
        dressHead()
        setNeedsLayout()
    }

    /// Has the app's view for `art` move across the top, asked for once, or nothing.
    private func spread(_ art: MidgarSidebarArt?) {
        guard art != canopyArt || (art != nil && !hasCanopy) else { return }
        canopyArt = art
        canopy.liveView = art.flatMap { liveViews?($0) }
    }

    /// Stands `item`'s card at the foot, or gives the foot back to the list.
    private func plant(_ item: MidgarSidebarItem?) {
        let isTaken = foot.show(item) { [weak self] in
            guard let self, let item = foot.item.flatMap({ self.items[$0.id] }) else { return }
            MidgarHaptics.shared.selection()
            follow(item)
        }
        guard isTaken != footStands else { return }
        footStands = isTaken
        setNeedsLayout()
    }

    /// Lets the list scroll on behind the standing card and come to rest above it, so its last row is never under it.
    private func clearFoot() {
        let covered = footStands ? glass.contentView.bounds.maxY - foot.frame.minY + MidgarSidebarStyle.footGap : 0
        let inset = max(0, covered - list.safeAreaInsets.bottom)
        guard abs(list.contentInset.bottom - inset) > 0.5 else { return }
        list.contentInset.bottom = inset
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
        let sections = content.sections.filter { seenSections.insert($0.id).inserted && !isOnlyTheFoot($0) }
        parts.appendSections((crownID == nil ? [] : [.crown]) + sections.map { .section($0.id) } + (content.footer == nil ? [] : [.footer]))
        if let crownID { parts.appendItems([.item(crownID)], toSection: .crown) }
        if content.footer != nil { parts.appendItems([.footer], toSection: .footer) }
        dataSource.apply(parts, animatingDifferences: false)
        let folded = memory.folded
        var seenItems = Set([crownID, footID].compactMap { $0 })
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

    /// Whether `section` lists nothing but the standing card, which leaves nothing of it in the list.
    private func isOnlyTheFoot(_ section: MidgarSidebarSection) -> Bool {
        footID != nil && !section.items.isEmpty && section.items.allSatisfy { $0.id == footID }
    }

    /// Draws again the cells on screen of items that kept their place and changed what they show. The list makes no
    /// cell ahead of showing it, so an item out of sight is drawn from the new content when it comes in. The tier takes a
    /// new height with it, since an offer brings a price under its action that was not there before.
    private func redraw(_ ids: [String]) {
        for id in ids {
            guard let indexPath = dataSource.indexPath(for: .item(id)), let cell = list.cellForItem(at: indexPath) else { continue }
            draw(cell, id)
            if cell is MidgarSidebarPremiumCell {
                UIView.performWithoutAnimation { cell.invalidateIntrinsicContentSize() }
            }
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
    /// The solid icon at the head, while it shows one.
    var debugIcon: MidgarSidebarIconView? { header.icon }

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
        case .item(let id): if case .shelf = items[id]?.kind { false } else { true }
        case .footer: true
        case .heading, nil: false
        }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        switch dataSource.itemIdentifier(for: indexPath) {
        case .item(let id):
            guard let item = items[id] else { return }
            MidgarHaptics.shared.selection()
            if case .premium(let premium) = item.kind, let campaign = premium.campaign, MidgarSidebarOffers.opened?(campaign) == true { return }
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
