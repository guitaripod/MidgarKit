#if canImport(UIKit) && os(iOS)
import UIKit

/// An item of the sidebar drawn as a card: a filled, rounded well where the system's sidebar draws a row's highlight,
/// so it lines up with the rows around it, darker while pressed, with a lock at its corner when it needs a purchase.
/// At the accessibility text sizes it stacks its parts instead of setting them side by side, as the system's lists do.
@available(iOS 17.0, *)
@MainActor
class MidgarSidebarCardCell: UICollectionViewListCell {
    private let lockMark = MidgarSidebarLockMark()
    private var widening: NSLayoutConstraint?

    /// The stack holding the card's first line of text, kept clear of the lock while the card is locked.
    var clearsLock: UIStackView? {
        didSet {
            clearsLock?.isLayoutMarginsRelativeArrangement = true
            keepClearOfLock()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityTraits = .button
        lockMark.translatesAutoresizingMaskIntoConstraints = false
        lockMark.isHidden = true
        contentView.addSubview(lockMark)
        NSLayoutConstraint.activate([
            lockMark.topAnchor.constraint(equalTo: contentView.topAnchor, constant: MidgarSidebarStyle.cardGap + MidgarSidebarStyle.cardInset),
            lockMark.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
        ])
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (cell: MidgarSidebarCardCell, _: UITraitCollection) in
            cell.fitTextSize()
            cell.keepClearOfLock()
        }
    }

    /// Whether text is at one of the accessibility sizes, where the card stacks its parts.
    var hasLargeText: Bool {
        traitCollection.preferredContentSizeCategory.isAccessibilityCategory
    }

    /// Whether the card's parts are stacked, one above the next.
    var isStacked: Bool { false }

    /// Lays the card out for the text size now set: each kind stacks its parts at the accessibility sizes.
    func fitTextSize() {}

    /// Sets `row`'s parts side by side and centred, or, at the accessibility text sizes, one above the next from the
    /// leading edge with `text` as wide as `across`, so it wraps at the card's width rather than at a letter's.
    func arrange(_ row: UIStackView, text: UIView, across: NSLayoutDimension) {
        let stacked = hasLargeText
        row.axis = stacked ? .vertical : .horizontal
        row.alignment = stacked ? .leading : .center
        if stacked, widening == nil {
            widening = text.widthAnchor.constraint(equalTo: across)
        }
        widening?.isActive = stacked
    }

    /// Gives `label` its usual `lines`, or as many as it needs at the accessibility text sizes.
    func fit(_ label: UILabel, lines: Int) {
        label.numberOfLines = hasLargeText ? 0 : lines
    }

    private func keepClearOfLock() {
        let room = lockMark.isHidden ? 0 : lockMark.intrinsicContentSize.width + MidgarSidebarStyle.lockGap
        clearsLock?.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 0, trailing: room)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)
        var background = MidgarSidebarPanel.rowBackground()
        background.backgroundColor = MidgarSidebarStyle.cardBackground(pressed: state.isHighlighted || state.isSelected)
        background.cornerRadius = MidgarSidebarStyle.cardRadius
        background.backgroundInsets.top = MidgarSidebarStyle.cardGap
        background.backgroundInsets.bottom = MidgarSidebarStyle.cardGap
        backgroundConfiguration = background
    }

    /// Fills the card with `content`, a little inside the well on every side.
    func hold(_ content: UIView) {
        content.translatesAutoresizingMaskIntoConstraints = false
        content.isUserInteractionEnabled = false
        contentView.insertSubview(content, belowSubview: lockMark)
        let margins = contentView.layoutMarginsGuide
        let inset = MidgarSidebarStyle.cardGap + MidgarSidebarStyle.cardInset
        let bottom = content.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -inset)
        bottom.priority = .defaultHigh
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: contentView.topAnchor, constant: inset),
            bottom,
            content.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: margins.trailingAnchor),
        ])
    }

    /// Shows the lock and gives VoiceOver `lockedLabel` for a card that needs a purchase, `spokenLabel` otherwise, then
    /// `value`; `names` are what Voice Control answers to, the card's title first.
    func speak(_ spokenLabel: String, value: String? = nil, lockedLabel: String?, names: [String]) {
        lockMark.isHidden = lockedLabel == nil
        accessibilityLabel = lockedLabel ?? spokenLabel
        accessibilityValue = value
        accessibilityUserInputLabels = names.filter { !$0.isEmpty }
        keepClearOfLock()
    }

    static func label(_ font: UIFont, _ color: UIColor, lines: Int) -> UILabel {
        let label = UILabel()
        label.font = font
        label.textColor = color
        label.numberOfLines = lines
        label.adjustsFontForContentSizeCategory = true
        return label
    }

    static func chevron() -> UIImageView {
        let chevron = UIImageView(image: UIImage(systemName: "chevron.forward", withConfiguration: UIImage.SymbolConfiguration(font: MidgarSidebarStyle.chevron)))
        chevron.tintColor = MidgarSidebarStyle.tertiaryLabel
        chevron.adjustsImageSizeForAccessibilityContentSizeCategory = true
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)
        return chevron
    }
}

/// A still over how far in, beside what a tap does, the title and what is left: "▶ Resume", the title, the detail.
@available(iOS 17.0, *)
final class MidgarSidebarLeadCell: MidgarSidebarCardCell {
    private let still = UIImageView()
    private let placeholder = UIImageView()
    private let track = UIView()
    private let fill = UIView()
    private let actionLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.leadAction, MidgarSidebarStyle.accent, lines: 1)
    private let titleLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.cardTitle, MidgarSidebarStyle.label, lines: 2)
    private let detailLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.cardDetail, MidgarSidebarStyle.secondaryLabel, lines: 2)
    private let row = UIStackView()
    private var fillWidth: NSLayoutConstraint?
    private var stillWidth: NSLayoutConstraint?
    private var art: MidgarSidebarArt?
    private var loading: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        still.contentMode = .scaleAspectFill
        still.clipsToBounds = true
        still.backgroundColor = MidgarSidebarStyle.label.withAlphaComponent(MidgarSidebarStyle.stillPlaceholder)
        still.layer.cornerRadius = MidgarSidebarStyle.stillRadius
        still.layer.cornerCurve = .continuous
        placeholder.preferredSymbolConfiguration = MidgarSidebarStyle.tileSymbol
        placeholder.tintColor = MidgarSidebarStyle.secondaryLabel
        placeholder.contentMode = .center
        track.backgroundColor = MidgarSidebarStyle.progressTrack
        fill.backgroundColor = MidgarSidebarStyle.accent
        for view in [placeholder, track, fill] {
            view.translatesAutoresizingMaskIntoConstraints = false
            still.addSubview(view)
        }
        let text = UIStackView(arrangedSubviews: [actionLabel, titleLabel, detailLabel])
        text.axis = .vertical
        text.spacing = MidgarSidebarStyle.cardLineSpacing
        text.setCustomSpacing(MidgarSidebarStyle.cardLineSpacing + 1, after: actionLabel)
        clearsLock = text
        row.addArrangedSubview(still)
        row.addArrangedSubview(text)
        row.spacing = MidgarSidebarStyle.cardSpacing
        hold(row)
        let size = MidgarSidebarStyle.stillSize
        let stillHeight = still.heightAnchor.constraint(equalToConstant: size.height)
        stillHeight.priority = .init(999)
        let stillWidth = still.widthAnchor.constraint(equalToConstant: size.width)
        self.stillWidth = stillWidth
        NSLayoutConstraint.activate([
            stillWidth,
            stillHeight,
            placeholder.centerXAnchor.constraint(equalTo: still.centerXAnchor),
            placeholder.centerYAnchor.constraint(equalTo: still.centerYAnchor),
            track.leadingAnchor.constraint(equalTo: still.leadingAnchor),
            track.trailingAnchor.constraint(equalTo: still.trailingAnchor),
            track.bottomAnchor.constraint(equalTo: still.bottomAnchor),
            track.heightAnchor.constraint(equalToConstant: MidgarSidebarStyle.progressHeight),
            fill.leadingAnchor.constraint(equalTo: track.leadingAnchor),
            fill.topAnchor.constraint(equalTo: track.topAnchor),
            fill.bottomAnchor.constraint(equalTo: track.bottomAnchor),
        ])
        fitTextSize()
    }

    override var isStacked: Bool { row.axis == .vertical }

    /// The still above the text at the accessibility sizes, beside it otherwise.
    override func fitTextSize() {
        if let text = clearsLock { arrange(row, text: text, across: row.widthAnchor) }
        fit(actionLabel, lines: 1)
        fit(titleLabel, lines: 2)
        fit(detailLabel, lines: 2)
    }

    func show(_ lead: MidgarSidebarLead, lockedLabel: String?, images: ((MidgarSidebarArt) async -> UIImage?)?) {
        actionLabel.attributedText = Self.action(lead.action, symbol: lead.actionSymbol)
        titleLabel.text = lead.title
        detailLabel.text = lead.detail
        detailLabel.isHidden = lead.detail == nil
        track.isHidden = lead.progress == nil
        fill.isHidden = lead.progress == nil
        fillWidth?.isActive = false
        fillWidth = fill.widthAnchor.constraint(equalTo: track.widthAnchor, multiplier: min(max(lead.progress ?? 0, 0), 1))
        fillWidth?.isActive = true
        speak(lead.spokenLabel, value: lead.spokenValue, lockedLabel: lockedLabel, names: [lead.title, lead.action])
        let size = MidgarSidebarStyle.stillSize
        stillWidth?.constant = lead.shape == .square ? size.height : size.width
        placeholder.image = lead.placeholderSymbol.flatMap { UIImage(systemName: $0) }
        load(lead.art, images: images)
    }

    /// "▶ Resume": a small mark before what a tap does.
    private static func action(_ title: String, symbol: String) -> NSAttributedString {
        let mark = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(font: MidgarSidebarStyle.leadActionMark))?
            .withTintColor(MidgarSidebarStyle.accent, renderingMode: .alwaysOriginal)
        let text = NSMutableAttributedString(attachment: NSTextAttachment(image: mark ?? UIImage()))
        text.append(NSAttributedString(string: " " + title))
        return text
    }

    private func load(_ art: MidgarSidebarArt?, images: ((MidgarSidebarArt) async -> UIImage?)?) {
        guard art != self.art else { return }
        self.art = art
        loading?.cancel()
        still.image = nil
        placeholder.isHidden = false
        guard let art, let images else { return }
        loading = Task { [weak self] in
            let image = await images(art)
            guard !Task.isCancelled, let self, self.art == art else { return }
            still.image = image
            placeholder.isHidden = image != nil
        }
    }
}

/// A rounded tile with a symbol, the mark of a status or an offer, with a dot at its corner that says how it is. With
/// Differentiate Without Colour on, the dot carries a glyph too: a tick, an exclamation mark or an ellipsis.
@available(iOS 17.0, *)
final class MidgarSidebarTile: UIView {
    /// Whether the dot carries a glyph whatever the setting says, for render tests; nil follows the setting.
    static var marksHealthOverride: Bool?

    private let symbol = UIImageView()
    private let dot = UIView()
    private let ring = UIView()
    private let mark = UIImageView()
    private var health: MidgarSidebarStatus.Health?
    private var sides: [(constraint: NSLayoutConstraint, ring: Bool)] = []

    init() {
        super.init(frame: .zero)
        backgroundColor = MidgarSidebarStyle.tileBackground
        layer.cornerRadius = MidgarSidebarStyle.tileRadius
        layer.cornerCurve = .continuous
        symbol.preferredSymbolConfiguration = MidgarSidebarStyle.tileSymbol
        symbol.tintColor = MidgarSidebarStyle.accent
        symbol.contentMode = .center
        ring.backgroundColor = MidgarSidebarStyle.surface
        mark.preferredSymbolConfiguration = MidgarSidebarStyle.healthMark
        mark.tintColor = MidgarSidebarStyle.onAvatar
        mark.contentMode = .center
        for view in [symbol, ring, dot, mark] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        let side = MidgarSidebarStyle.tileSide
        let inset = MidgarSidebarStyle.dotInset
        sides = [
            (ring.widthAnchor.constraint(equalToConstant: MidgarSidebarStyle.ringSide), true),
            (ring.heightAnchor.constraint(equalToConstant: MidgarSidebarStyle.ringSide), true),
            (dot.widthAnchor.constraint(equalToConstant: MidgarSidebarStyle.dotSide), false),
            (dot.heightAnchor.constraint(equalToConstant: MidgarSidebarStyle.dotSide), false),
        ]
        NSLayoutConstraint.activate(sides.map(\.constraint) + [
            widthAnchor.constraint(equalToConstant: side),
            heightAnchor.constraint(equalToConstant: side),
            symbol.centerXAnchor.constraint(equalTo: centerXAnchor),
            symbol.centerYAnchor.constraint(equalTo: centerYAnchor),
            ring.centerXAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            ring.centerYAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
            dot.centerXAnchor.constraint(equalTo: ring.centerXAnchor),
            dot.centerYAnchor.constraint(equalTo: ring.centerYAnchor),
            mark.centerXAnchor.constraint(equalTo: dot.centerXAnchor),
            mark.centerYAnchor.constraint(equalTo: dot.centerYAnchor),
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(colourSettingChanged), name: UIAccessibility.differentiateWithoutColorDidChangeNotification, object: nil)
        show(symbol: "circle", health: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Whether the dot carries a glyph as well as its colour.
    var marksHealth: Bool {
        Self.marksHealthOverride ?? UIAccessibility.shouldDifferentiateWithoutColor
    }

    /// Green while it is well, red when it is not, grey while it is being asked; no dot at all without a health.
    func show(symbol name: String, health: MidgarSidebarStatus.Health?) {
        symbol.image = UIImage(systemName: name)
        self.health = health
        paintHealth()
    }

    @objc private func colourSettingChanged() {
        paintHealth()
    }

    private func paintHealth() {
        let marked = marksHealth && health != nil
        for side in sides {
            side.constraint.constant = switch (side.ring, marked) {
            case (true, false): MidgarSidebarStyle.ringSide
            case (true, true): MidgarSidebarStyle.markedRingSide
            case (false, false): MidgarSidebarStyle.dotSide
            case (false, true): MidgarSidebarStyle.markedDotSide
            }
        }
        ring.layer.cornerRadius = (marked ? MidgarSidebarStyle.markedRingSide : MidgarSidebarStyle.ringSide) / 2
        dot.layer.cornerRadius = (marked ? MidgarSidebarStyle.markedDotSide : MidgarSidebarStyle.dotSide) / 2
        dot.isHidden = health == nil
        ring.isHidden = health == nil
        mark.isHidden = !marked
        switch health {
        case .good:
            dot.backgroundColor = MidgarSidebarStyle.good
            mark.image = UIImage(systemName: "checkmark")
        case .trouble:
            dot.backgroundColor = MidgarSidebarStyle.destructive
            mark.image = UIImage(systemName: "exclamationmark")
        case .asking, nil:
            dot.backgroundColor = MidgarSidebarStyle.tertiaryLabel
            mark.image = UIImage(systemName: "ellipsis")
        }
    }
}

/// A view that stays a capsule at any height: it rounds itself whenever its own bounds settle.
@available(iOS 17.0, *)
final class MidgarSidebarCapsule: UIView {
    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
    }
}

/// A status at a glance: its tile, its name, how it is and what it has done, and a chevron. A tap opens it.
@available(iOS 17.0, *)
final class MidgarSidebarStatusCell: MidgarSidebarCardCell {
    private let tile = MidgarSidebarTile()
    private let titleLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.cardTitle, MidgarSidebarStyle.label, lines: 1)
    private let statusLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.cardDetail, MidgarSidebarStyle.secondaryLabel, lines: 2)
    private let talliesLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.cardDetail, MidgarSidebarStyle.tertiaryLabel, lines: 2)
    private let chevron = MidgarSidebarCardCell.chevron()
    private let row = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        let text = UIStackView(arrangedSubviews: [titleLabel, statusLabel, talliesLabel])
        text.axis = .vertical
        text.spacing = MidgarSidebarStyle.cardLineSpacing
        clearsLock = text
        for view in [tile, text, chevron] {
            row.addArrangedSubview(view)
        }
        row.spacing = MidgarSidebarStyle.cardSpacing
        hold(row)
        fitTextSize()
    }

    override var isStacked: Bool { row.axis == .vertical }

    /// The tile above the text at the accessibility sizes, with no chevron, since the whole card is the button.
    override func fitTextSize() {
        if let text = clearsLock { arrange(row, text: text, across: row.widthAnchor) }
        chevron.isHidden = hasLargeText
        fit(titleLabel, lines: 1)
        fit(statusLabel, lines: 2)
        fit(talliesLabel, lines: 2)
    }

    func show(_ status: MidgarSidebarStatus, lockedLabel: String?) {
        tile.show(symbol: status.symbol, health: status.health)
        titleLabel.text = status.title
        statusLabel.text = status.status
        statusLabel.textColor = status.isAlarming ? MidgarSidebarStyle.destructive : MidgarSidebarStyle.secondaryLabel
        talliesLabel.text = Self.line(of: status.tallies)
        talliesLabel.isHidden = status.tallies.isEmpty
        speak(status.spokenLabel, lockedLabel: lockedLabel, names: [status.title])
    }

    /// The tallies on one line that wraps only between them, never inside one: "1,284 episodes matched ·" over
    /// "37 recaps written", not "… · 37" over "recaps written".
    static func line(of tallies: [String]) -> String {
        tallies.map { $0.replacingOccurrences(of: " ", with: "\u{00A0}") }.joined(separator: "\u{00A0}· ")
    }
}

/// An offer: its tile, a headline, a line on it and the action in the accent's capsule. A tap takes it up.
@available(iOS 17.0, *)
final class MidgarSidebarOfferCell: MidgarSidebarCardCell {
    private let tile = MidgarSidebarTile()
    private let titleLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.cardTitle, MidgarSidebarStyle.label, lines: 2)
    private let bodyLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.cardDetail, MidgarSidebarStyle.secondaryLabel, lines: 0)
    private let action = UILabel()
    private let pill = MidgarSidebarCapsule()
    private let head = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        action.font = MidgarSidebarStyle.capsule
        action.textColor = MidgarSidebarStyle.onAccent
        action.adjustsFontForContentSizeCategory = true
        action.translatesAutoresizingMaskIntoConstraints = false
        pill.backgroundColor = MidgarSidebarStyle.accent
        pill.layer.cornerCurve = .continuous
        pill.addSubview(action)
        let padding = MidgarSidebarStyle.capsulePadding
        NSLayoutConstraint.activate([
            action.topAnchor.constraint(equalTo: pill.topAnchor, constant: padding.top),
            action.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -padding.bottom),
            action.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: padding.left),
            action.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -padding.right),
        ])
        head.addArrangedSubview(tile)
        head.addArrangedSubview(titleLabel)
        head.spacing = MidgarSidebarStyle.cardSpacing
        clearsLock = head
        let pillRow = UIStackView(arrangedSubviews: [pill, UIView()])
        let column = UIStackView(arrangedSubviews: [head, bodyLabel, pillRow])
        column.axis = .vertical
        column.spacing = MidgarSidebarStyle.cardColumnSpacing
        column.setCustomSpacing(MidgarSidebarStyle.cardSpacing, after: bodyLabel)
        hold(column)
        fitTextSize()
    }

    override var isStacked: Bool { head.axis == .vertical }

    /// The tile above the headline at the accessibility sizes, beside it otherwise.
    override func fitTextSize() {
        arrange(head, text: titleLabel, across: head.layoutMarginsGuide.widthAnchor)
        fit(titleLabel, lines: 2)
        action.numberOfLines = hasLargeText ? 0 : 1
    }

    func show(_ offer: MidgarSidebarOffer, lockedLabel: String?) {
        tile.show(symbol: offer.symbol, health: nil)
        titleLabel.text = offer.title
        bodyLabel.text = offer.body
        action.text = offer.action
        speak(offer.spokenLabel, value: offer.spokenValue, lockedLabel: lockedLabel, names: [offer.title, offer.action])
    }
}

/// The small lock beside an item that needs a purchase.
@available(iOS 17.0, *)
final class MidgarSidebarLockMark: UIImageView {
    init() {
        super.init(image: UIImage(systemName: "lock.fill", withConfiguration: UIImage.SymbolConfiguration(font: MidgarSidebarStyle.lock)))
        tintColor = MidgarSidebarStyle.tertiaryLabel
        adjustsImageSizeForAccessibilityContentSizeCategory = true
        isAccessibilityElement = false
        setContentHuggingPriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}
#endif
