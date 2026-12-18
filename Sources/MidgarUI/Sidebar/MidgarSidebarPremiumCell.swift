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

        let column = UIStackView(arrangedSubviews: [titleLabel, bodyLabel, pill, detailLabel])
        column.axis = .vertical
        column.spacing = MidgarSidebarStyle.cardLineSpacing + 2
        column.setCustomSpacing(MidgarSidebarStyle.premiumActionGap, after: bodyLabel)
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

    override func fitTextSize() {
        fit(titleLabel, lines: 2)
        fit(bodyLabel, lines: 3)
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
        hero?.frame = CGRect(x: 0, y: 0, width: stage.bounds.width, height: MidgarSidebarStyle.premiumStageHeight)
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
        hero.surface = .dark
        hero.reachesTop = false
        hero.bleed = MidgarSidebarStyle.premiumBleed
        hero.isOutOfSight = true
        stage.addSubview(hero)
        self.hero = hero
        setNeedsLayout()
        return hero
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
    #endif
}
#endif
