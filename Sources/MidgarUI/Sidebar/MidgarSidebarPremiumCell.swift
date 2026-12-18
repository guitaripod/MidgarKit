#if canImport(UIKit) && os(iOS)
import MidgarStage
import UIKit

/// The app's top tier on a stage: the paywall's hero running at the top of a dark card, the tier's name and mark over
/// it, then the headline, a line on what it holds, the action across the card and the price under it. The hero draws
/// only while the panel shows and the card is on screen, swells once as the panel comes to rest open, and keeps the
/// cards it hangs across redraws.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarPremiumCell: MidgarSidebarCardCell {
    private let stage = UIView()
    private let ground = CAGradientLayer()
    private var hero: MidgarHeroView?
    private let mark = UIImageView()
    private let nameLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.premiumName, MidgarSidebarStyle.premiumNameColor, lines: 1)
    private let titleLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.premiumTitle, .white, lines: 2)
    private let bodyLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.cardDetail, MidgarSidebarStyle.premiumBody, lines: 3)
    private let captionLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.premiumCaption, .white, lines: 2)
    private let captionSizer = MidgarSidebarCardCell.label(MidgarSidebarStyle.premiumCaption, .clear, lines: 2)
    private let tourLine = UIView()
    private var shownCaption: String?
    private let detailLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.cardDetail, MidgarSidebarStyle.premiumDetail, lines: 1)
    private let actionLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.premiumAction, .white, lines: 1)
    private let actionMark = UIImageView()
    private let pill = MidgarSidebarCapsule()
    private var shown: MidgarSidebarPremium?
    private var loading: Task<Void, Never>?

    /// Where the stage's pictures come from: the panel, which asks the app once for each and keeps them.
    var cards: ((MidgarSidebarPremium) async -> [MidgarHeroCard])?

    /// Whether the panel is out, even in part.
    var panelShows = false {
        didSet { placeHero() }
    }

    /// Whether the list shows this card now, rather than keeping it scrolled away.
    var isDisplayed = false {
        didSet { placeHero() }
    }

    /// When the stage last swelled for an opening panel, shared by every card so a panel opened again and again stays calm.
    private static var lastWelcome: ContinuousClock.Instant?

    override init(frame: CGRect) {
        super.init(frame: frame)
        overrideUserInterfaceStyle = .dark
        buildStage()
        buildText()
        fitTextSize()
    }

    private func buildStage() {
        stage.backgroundColor = MidgarSidebarStyle.premiumGround
        stage.clipsToBounds = true
        stage.layer.cornerRadius = MidgarSidebarStyle.premiumRadius
        stage.layer.cornerCurve = .continuous
        stage.layer.borderWidth = 1
        stage.layer.addSublayer(ground)
        ground.startPoint = CGPoint(x: 0.5, y: 0)
        ground.endPoint = CGPoint(x: 0.5, y: 1)
    }

    private func buildText() {
        mark.preferredSymbolConfiguration = UIImage.SymbolConfiguration(font: MidgarSidebarStyle.premiumName)
        mark.adjustsImageSizeForAccessibilityContentSizeCategory = true
        mark.setContentHuggingPriority(.required, for: .horizontal)
        let name = UIStackView(arrangedSubviews: [mark, nameLabel])
        name.spacing = 5
        name.alignment = .center
        for label in [nameLabel, titleLabel] {
            label.layer.shadowColor = UIColor.black.cgColor
            label.layer.shadowOpacity = 0.45
            label.layer.shadowRadius = 6
            label.layer.shadowOffset = .zero
        }

        actionMark.image = UIImage(systemName: "arrow.forward")
        actionMark.preferredSymbolConfiguration = UIImage.SymbolConfiguration(font: MidgarSidebarStyle.premiumAction)
        actionMark.adjustsImageSizeForAccessibilityContentSizeCategory = true
        actionMark.setContentHuggingPriority(.required, for: .horizontal)
        let action = UIStackView(arrangedSubviews: [actionLabel, actionMark])
        action.spacing = 6
        action.alignment = .center
        action.translatesAutoresizingMaskIntoConstraints = false
        actionLabel.textAlignment = .center
        pill.layer.cornerCurve = .continuous
        pill.addSubview(action)
        detailLabel.textAlignment = .center

        buildTourLine()
        let column = UIStackView(arrangedSubviews: [titleLabel, bodyLabel, tourLine, pill, detailLabel])
        column.axis = .vertical
        column.spacing = MidgarSidebarStyle.cardLineSpacing + 2
        column.setCustomSpacing(MidgarSidebarStyle.premiumActionGap, after: bodyLabel)
        column.setCustomSpacing(MidgarSidebarStyle.premiumActionGap, after: tourLine)
        column.setCustomSpacing(MidgarSidebarStyle.cardColumnSpacing, after: pill)
        clearsLock = name
        for view in [name, column] {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.isUserInteractionEnabled = false
            contentView.addSubview(view)
        }
        let margins = contentView.layoutMarginsGuide
        let gap = MidgarSidebarStyle.cardGap
        let bottom = column.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -(gap + MidgarSidebarStyle.premiumPadding))
        bottom.priority = .defaultHigh
        let padding = MidgarSidebarStyle.premiumActionPadding
        NSLayoutConstraint.activate([
            name.topAnchor.constraint(equalTo: contentView.topAnchor, constant: gap + MidgarSidebarStyle.premiumPadding),
            name.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            name.trailingAnchor.constraint(lessThanOrEqualTo: margins.trailingAnchor),
            column.topAnchor.constraint(equalTo: contentView.topAnchor, constant: gap + MidgarSidebarStyle.premiumStageHeight),
            column.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            column.trailingAnchor.constraint(equalTo: margins.trailingAnchor),
            bottom,
            action.topAnchor.constraint(equalTo: pill.topAnchor, constant: padding),
            action.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -padding),
            action.centerXAnchor.constraint(equalTo: pill.centerXAnchor),
            action.leadingAnchor.constraint(greaterThanOrEqualTo: pill.leadingAnchor, constant: padding * 2),
            pill.heightAnchor.constraint(greaterThanOrEqualToConstant: MidgarSidebarStyle.premiumActionHeight),
        ])
    }

    /// The card is always one part above the next: the stage, the headline, the line, the action.
    override var isStacked: Bool { true }

    /// The tour's line: the caption in front, over an invisible copy of the longest caption that holds the line's
    /// height, so the card never changes size as the hand moves on.
    private func buildTourLine() {
        captionSizer.isAccessibilityElement = false
        for label in [captionSizer, captionLabel] {
            label.translatesAutoresizingMaskIntoConstraints = false
            tourLine.addSubview(label)
        }
        NSLayoutConstraint.activate([
            captionSizer.topAnchor.constraint(equalTo: tourLine.topAnchor),
            captionSizer.bottomAnchor.constraint(equalTo: tourLine.bottomAnchor),
            captionSizer.leadingAnchor.constraint(equalTo: tourLine.leadingAnchor),
            captionSizer.trailingAnchor.constraint(equalTo: tourLine.trailingAnchor),
            captionLabel.topAnchor.constraint(equalTo: tourLine.topAnchor),
            captionLabel.leadingAnchor.constraint(equalTo: tourLine.leadingAnchor),
            captionLabel.trailingAnchor.constraint(equalTo: tourLine.trailingAnchor),
        ])
    }

    override func fitTextSize() {
        fit(titleLabel, lines: 2)
        fit(bodyLabel, lines: 3)
        fit(captionLabel, lines: 3)
        fit(captionSizer, lines: 3)
        fit(detailLabel, lines: 1)
        fit(actionLabel, lines: 1)
        fit(nameLabel, lines: 1)
    }

    /// The card is the stage itself, drawn where the other cards draw their wells, lighter while pressed.
    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)
        guard var background = backgroundConfiguration else { return }
        background.backgroundColor = .clear
        background.cornerRadius = MidgarSidebarStyle.premiumRadius
        background.customView = stage
        backgroundConfiguration = background
        stage.alpha = state.isHighlighted || state.isSelected ? MidgarSidebarStyle.premiumPressedAlpha : 1
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ground.frame = stage.bounds
        CATransaction.commit()
        let band = MidgarSidebarStyle.premiumNameBand
        hero?.frame = CGRect(x: 0, y: band, width: stage.bounds.width, height: MidgarSidebarStyle.premiumStageHeight - band)
    }

    func show(_ premium: MidgarSidebarPremium, lockedLabel: String?) {
        let tint = MidgarSidebarStyle.tinted(premium.tint)
        mark.image = UIImage(systemName: premium.symbol)
        mark.tintColor = tint
        nameLabel.attributedText = NSAttributedString(
            string: premium.name.localizedUppercase, attributes: [.kern: MidgarSidebarStyle.premiumNameKern]
        )
        titleLabel.text = premium.title
        bodyLabel.text = premium.body
        bodyLabel.isHidden = premium.tours
        tourLine.isHidden = !premium.tours
        captionLabel.textColor = MidgarSidebarStyle.premiumCaptionColor(premium.tint)
        captionSizer.text = premium.cards.compactMap(\.caption).max { $0.count < $1.count }
        if shown?.cards != premium.cards { show(caption: premium.caption(of: hero?.front), animated: false) }
        actionLabel.text = premium.action
        let onTint = MidgarSidebarStyle.premiumOnTint(premium.tint)
        actionLabel.textColor = onTint
        actionMark.tintColor = onTint
        pill.backgroundColor = tint
        detailLabel.text = premium.detail
        detailLabel.isHidden = premium.detail == nil
        stage.layer.borderColor = tint.withAlphaComponent(MidgarSidebarStyle.premiumEdge).cgColor
        ground.colors = MidgarSidebarStyle.premiumGround(premium.tint).map(\.cgColor)
        speak(premium.spokenLabel, value: premium.spokenValue, lockedLabel: lockedLabel, names: [premium.action, premium.title, premium.name])
        raise(premium)
    }

    /// Puts the hero on the stage once, then gives it the look and the cards of `premium` whenever they change.
    private func raise(_ premium: MidgarSidebarPremium) {
        let hero = hero ?? makeHero(premium.look)
        hero.look = premium.look
        let changed = shown?.cards != premium.cards || shown?.symbol != premium.symbol || shown?.tint != premium.tint
        shown = premium
        guard changed, let cards else { return }
        loading?.cancel()
        loading = Task { [weak self, weak hero] in
            let hung = await cards(premium)
            guard !Task.isCancelled, let hero, self?.shown == premium else { return }
            hero.show(hung)
        }
    }

    private func makeHero(_ look: MidgarHeroLook) -> MidgarHeroView {
        let hero = MidgarHeroView(label: "Sidebar hero", look: look)
        hero.onFront = { [weak self] id in self?.turned(to: id) }
        hero.surface = .dark
        hero.reachesTop = false
        hero.bleed = MidgarSidebarStyle.premiumBleed
        hero.isOutOfSight = true
        stage.addSubview(hero)
        self.hero = hero
        setNeedsLayout()
        return hero
    }

    /// Another card took the front of the hand: the tour's line names it.
    private func turned(to id: String) {
        guard let premium = shown, premium.tours else { return }
        show(caption: premium.caption(of: id), animated: true)
    }

    /// Puts `caption` on the tour's line. A change fades the old line out before the new one comes in, since two lines
    /// crossing read as neither.
    private func show(caption: String?, animated: Bool) {
        guard caption != shownCaption else { return }
        shownCaption = caption
        guard animated, !UIAccessibility.isReduceMotionEnabled, window != nil else {
            captionLabel.layer.removeAllAnimations()
            captionLabel.alpha = 1
            write(caption)
            return
        }
        UIView.animate(withDuration: MidgarSidebarStyle.premiumCaptionFade, delay: 0, options: [.beginFromCurrentState, .curveEaseIn]) {
            self.captionLabel.alpha = 0
        } completion: { _ in
            guard self.shownCaption == caption else { return }
            self.write(caption)
            UIView.animate(withDuration: MidgarSidebarStyle.premiumCaptionFade * 1.4, delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
                self.captionLabel.alpha = 1
            }
        }
    }

    /// Puts `caption` on the line and lays the line out at once, so a caption that wraps where the last one did not is
    /// never drawn at the last one's height and cut short.
    private func write(_ caption: String?) {
        captionLabel.text = caption
        tourLine.setNeedsLayout()
        tourLine.layoutIfNeeded()
    }

    /// The hero draws only while the panel is out and the card is on screen; otherwise it holds its last frame.
    private func placeHero() {
        hero?.isOutOfSight = !(panelShows && isDisplayed)
    }

    /// The panel came to rest open with this card in view: the stage swells once, at most once a minute.
    func welcome() {
        guard let hero, panelShows, isDisplayed else { return }
        let now = ContinuousClock.now
        if let last = Self.lastWelcome, now - last < MidgarSidebarStyle.premiumWelcomeEvery { return }
        Self.lastWelcome = now
        hero.pulse()
    }

    #if DEBUG
    /// Whether the hero is drawing now, for tests.
    var heroDraws: Bool { hero.map { !$0.isOutOfSight } ?? false }

    /// What the tour's line says now, for tests.
    var tourCaption: String? { tourLine.isHidden ? nil : captionLabel.text }

    /// Turns the tour as the hero does when the card `id` takes the front, for tests.
    func debugTurn(to id: String) { turned(to: id) }
    #endif
}
#endif
