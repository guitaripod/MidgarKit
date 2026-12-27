#if os(iOS)
import MidgarMedia
import MidgarUI
import UIKit

/// The answers a control takes, each a chip. A shape is drawn on its chip as well as named, and where one answer costs more
/// than another every chip says what the whole will cost with it.
final class MediaChoiceView: UIView {
    var onPick: ((MediaValue) -> Void)?

    private let flow = MediaFlowView()
    private let control: MediaControl
    private let look: MediaStageLook
    private var chips: [(option: MediaOption, button: UIButton)] = []

    init(_ control: MediaControl, look: MediaStageLook) {
        self.control = control
        self.look = look
        super.init(frame: .zero)
        chips = control.options.map { ($0, chip($0)) }
        flow.least = CGSize(width: control.meaning == .shape ? 62 : 52, height: 44)
        flow.parts = chips.map(\.button)
        flow.translatesAutoresizingMaskIntoConstraints = false
        addSubview(flow)
        NSLayoutConstraint.activate([
            flow.topAnchor.constraint(equalTo: topAnchor), flow.bottomAnchor.constraint(equalTo: bottomAnchor),
            flow.leadingAnchor.constraint(equalTo: leadingAnchor), flow.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not available") }

    private func chip(_ option: MediaOption) -> UIButton {
        let button = UIButton(configuration: .plain())
        button.translatesAutoresizingMaskIntoConstraints = false
        button.accessibilityLabel = MediaWords.spoken(option, of: control)
        button.addAction(UIAction { [weak self] _ in self?.pick(option.value) }, for: .primaryActionTriggered)
        button.midgarLiftsOnHover(cornerRadius: 14)
        return button
    }

    private func pick(_ value: MediaValue) {
        MidgarHaptics.shared.selection()
        onPick?(value)
    }

    /// Marks what is chosen and closes what the other choices rule out.
    func show(_ value: MediaValue, open: [MediaOption], price: (MediaOption) -> String?) {
        for (option, button) in chips {
            let isChosen = option.value == value
            let isOpen = open.contains { $0.value == option.value }
            let cost = price(option)
            button.isEnabled = isOpen
            button.accessibilityTraits = isChosen ? [.button, .selected] : .button
            button.accessibilityValue = cost
            button.configuration = face(option, cost: cost, isChosen: isChosen, isOpen: isOpen)
        }
        if control.hasPrices { flow.remeasure() }
    }

    /// The words keep the colour of words when their chip is chosen, which reads better on its tint than the accent.
    private func face(_ option: MediaOption, cost: String?, isChosen: Bool, isOpen: Bool) -> UIButton.Configuration {
        var face = UIButton.Configuration.plain()
        var words = AttributedString(MediaWords.option(option, of: control))
        words.font = look.headline().withEvenDigits
        if isOpen { words.foregroundColor = look.label }
        face.attributedTitle = words
        face.titleLineBreakMode = .byWordWrapping
        if let cost {
            var line = AttributedString(cost)
            line.font = look.detail().withEvenDigits
            if isOpen { line.foregroundColor = look.secondaryLabel }
            face.attributedSubtitle = line
            face.titleAlignment = .center
            face.titlePadding = 2
        }
        face.baseForegroundColor = isChosen ? look.accent : look.label
        face.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14)
        face.background.cornerRadius = 14
        face.background.backgroundColor = isChosen ? look.accent.withAlphaComponent(0.14) : look.surface
        face.background.strokeColor = isChosen ? look.accent : look.secondaryLabel.withAlphaComponent(0.25)
        face.background.strokeWidth = isChosen ? 2 : 1
        if control.meaning == .shape {
            face.image = Self.drawing(of: option.ratio)
            face.imagePlacement = .top
            face.imagePadding = 7
        }
        return face
    }

    /// An outline that stands as the picture will. Without a shape it is a sparkle: the model decides.
    private static func drawing(of ratio: Double?) -> UIImage? {
        let room = CGSize(width: 26, height: 26)
        guard let ratio else {
            return UIImage(systemName: "sparkles", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium))?
                .centred(in: room)
        }
        let place = CGRect(MediaRect(x: 1, y: 1, width: 24, height: 24).fitting(ratio: ratio))
        return UIGraphicsImageRenderer(size: room).image { _ in
            let outline = UIBezierPath(roundedRect: place, cornerRadius: 3.5)
            outline.lineWidth = 2
            UIColor.black.setStroke()
            outline.stroke()
        }.withRenderingMode(.alwaysTemplate)
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if previous?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory { flow.remeasure() }
    }
}

private extension UIImage {
    /// The same mark in the middle of a room of this size, so it lines up with the ones beside it.
    func centred(in room: CGSize) -> UIImage {
        UIGraphicsImageRenderer(size: room).image { _ in
            draw(at: CGPoint(x: (room.width - size.width) / 2, y: (room.height - size.height) / 2))
        }.withRenderingMode(.alwaysTemplate)
    }
}
#endif
