#if canImport(UIKit) && os(iOS)
import MidgarStage
import UIKit

/// The app's top tier at the top of the panel: the tier's name and mark, room for the hero the panel's crown hangs
/// behind it, then the headline, a line on what it holds or the tour of the hero's cards, the action across the panel
/// and the price under it, all drawn clear over the crown's dark ground.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarPremiumCell: MidgarSidebarCardCell {
    private let mark = UIImageView()
    private let nameLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.premiumName, MidgarSidebarStyle.premiumNameColor, lines: 1)
    private let titleLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.premiumTitle, .white, lines: 3)
    private let bodyLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.cardDetail, MidgarSidebarStyle.premiumBody, lines: 3)
    private let captionLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.premiumCaption, .white, lines: 2)
    private let captionSizer = MidgarSidebarCardCell.label(MidgarSidebarStyle.premiumCaption, .clear, lines: 2)
    private let tourLine = UIView()
    private var shownCaption: String?
    private let detailLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.cardDetail, MidgarSidebarStyle.premiumDetail, lines: 3)
    private let actionLabel = MidgarSidebarCardCell.label(MidgarSidebarStyle.premiumAction, .white, lines: 1)
    private let actionMark = UIImageView()
    private let pill = MidgarSidebarCapsule()
    private var shown: MidgarSidebarPremium?

    override init(frame: CGRect) {
        super.init(frame: frame)
        overrideUserInterfaceStyle = .dark
        buildText()
        fitTextSize()
    }

    private func buildText() {
        mark.preferredSymbolConfiguration = UIImage.SymbolConfiguration(font: MidgarSidebarStyle.premiumName)
        mark.adjustsImageSizeForAccessibilityContentSizeCategory = true
        mark.setContentHuggingPriority(.required, for: .horizontal)
        let name = UIStackView(arrangedSubviews: [mark, nameLabel])
        name.spacing = 5
        name.alignment = .center
        keepInBand(name)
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
        let bottom = column.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -MidgarSidebarStyle.premiumCrownFade)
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

    /// Keeps the tier's name on one line in the band above the hero's cards, which hang at the same height at every text
    /// size: a long name draws smaller, and the largest text sizes stop growing where the next would reach the cards.
    private func keepInBand(_ name: UIView) {
        nameLabel.adjustsFontSizeToFitWidth = true
        nameLabel.minimumScaleFactor = 0.5
        nameLabel.baselineAdjustment = .alignCenters
        name.maximumContentSizeCategory = .accessibilityExtraLarge
    }

    /// The tier is always one part above the next: the name, the hero, the headline, the line, the action.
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
        fit(titleLabel, lines: 3)
        fit(bodyLabel, lines: 3)
        fit(captionLabel, lines: 3)
        fit(captionSizer, lines: 3)
        fit(detailLabel, lines: 3)
        fit(actionLabel, lines: 1)
    }

    /// The tier has no card of its own: the crown behind it is its ground, and the text dims while pressed.
    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)
        backgroundConfiguration = .clear()
        contentView.alpha = state.isHighlighted || state.isSelected ? MidgarSidebarStyle.premiumPressedAlpha : 1
    }

    /// Shows `premium`, its tour's line naming the card `front` of the hand.
    func show(_ premium: MidgarSidebarPremium, front: String?, lockedLabel: String?) {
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
        if shown?.cards != premium.cards { show(caption: premium.caption(of: front), animated: false) }
        actionLabel.text = premium.action
        let onTint = MidgarSidebarStyle.premiumOnTint(premium.tint)
        actionLabel.textColor = onTint
        actionMark.tintColor = onTint
        pill.backgroundColor = tint
        detailLabel.attributedText = Self.costLine(premium)
        detailLabel.isHidden = premium.detail == nil && premium.price == nil
        speak(premium.spokenLabel, value: premium.spokenValue, lockedLabel: lockedLabel, names: [premium.action, premium.title, premium.name])
        shown = premium
    }

    /// The lines under the action: the regular price struck through and what the tier costs now while an offer is on,
    /// then the tier's own line.
    private static func costLine(_ premium: MidgarSidebarPremium) -> NSAttributedString {
        let quiet: [NSAttributedString.Key: Any] = [.foregroundColor: MidgarSidebarStyle.premiumDetail, .font: MidgarSidebarStyle.cardDetail]
        let line = NSMutableAttributedString()
        if let price = premium.price {
            if let regular = price.regular {
                line.append(NSAttributedString(string: regular, attributes: quiet.merging([.strikethroughStyle: NSUnderlineStyle.single.rawValue]) { $1 }))
                line.append(NSAttributedString(string: "\u{2002}", attributes: quiet))
            }
            line.append(NSAttributedString(string: price.now, attributes: [.foregroundColor: UIColor.white, .font: MidgarSidebarStyle.premiumAction]))
        }
        if let detail = premium.detail {
            line.append(NSAttributedString(string: (premium.price == nil ? "" : "\n") + detail, attributes: quiet))
        }
        return line
    }

    /// Another card took the front of the hand: the tour's line names it.
    func turned(to id: String) {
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

    #if DEBUG
    /// What the tour's line says now, for tests.
    var tourCaption: String? { tourLine.isHidden ? nil : captionLabel.text }

    /// Where the tier's name stands in the card, and how wide it would be drawn as small as it may get, for tests.
    var nameBand: (frame: CGRect, narrowest: CGFloat) {
        (nameLabel.convert(nameLabel.bounds, to: self), nameLabel.intrinsicContentSize.width * nameLabel.minimumScaleFactor)
    }
    #endif
}
#endif
