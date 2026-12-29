#if canImport(UIKit) && os(iOS)
import UIKit

/// The prompt box's one button. A change of verb is the glyph replacing itself, and the plate springs as the box gains
/// its first words. The plate moves, never the button itself, whose frame the touch belongs to.
@available(iOS 17.0, *)
@MainActor
final class MidgarPromptButton: UIControl {
    private let plate = UIView()
    private let glyph = UIImageView()
    private let spark = UIImageView()
    private let style: MidgarPromptBoxStyle
    private(set) var face: MidgarPromptFace?

    var onHold: (() -> Void)?

    /// How far around the plate a finger still counts, up to the 44 points a finger needs.
    private var reach: CGFloat { max(0, (44 - style.metrics.button) / 2) }

    init(style: MidgarPromptBoxStyle) {
        self.style = style
        super.init(frame: .zero)
        isAccessibilityElement = true
        accessibilityTraits = .button
        plate.isUserInteractionEnabled = false
        plate.backgroundColor = style.accent
        plate.layer.cornerRadius = style.metrics.button / 2
        glyph.contentMode = .center
        glyph.tintColor = style.onAccent
        spark.image = UIImage(systemName: "sparkle", withConfiguration: UIImage.SymbolConfiguration(pointSize: 8, weight: .black))
        spark.contentMode = .center
        spark.tintColor = style.onAccent
        spark.backgroundColor = style.spark
        spark.layer.cornerRadius = 8
        spark.alpha = 0
        for (part, holder) in [(plate, self), (glyph, plate), (spark, self)] as [(UIView, UIView)] {
            part.translatesAutoresizingMaskIntoConstraints = false
            holder.addSubview(part)
        }
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: style.metrics.button),
            heightAnchor.constraint(equalToConstant: style.metrics.button),
            plate.topAnchor.constraint(equalTo: topAnchor), plate.bottomAnchor.constraint(equalTo: bottomAnchor),
            plate.leadingAnchor.constraint(equalTo: leadingAnchor), plate.trailingAnchor.constraint(equalTo: trailingAnchor),
            glyph.centerXAnchor.constraint(equalTo: plate.centerXAnchor), glyph.centerYAnchor.constraint(equalTo: plate.centerYAnchor),
            spark.widthAnchor.constraint(equalToConstant: 16), spark.heightAnchor.constraint(equalToConstant: 16),
            spark.centerXAnchor.constraint(equalTo: trailingAnchor, constant: -3),
            spark.centerYAnchor.constraint(equalTo: topAnchor, constant: 3),
        ])
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(held))
        hold.minimumPressDuration = 0.35
        addGestureRecognizer(hold)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Wears a face. `arms` says that the box has just gained its first words.
    func show(_ next: MidgarPromptFace, arms: Bool) {
        guard next != face else { return }
        let symbol = face?.symbol
        face = next
        isEnabled = next.acts
        accessibilityLabel = next.label
        accessibilityHint = next.hint
        accessibilityCustomActions = next.held.map { name in
            [UIAccessibilityCustomAction(name: name) { [weak self] _ in
                self?.onHold?()
                return true
            }]
        }
        let image = UIImage(systemName: next.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: style.metrics.glyph, weight: .bold))
        let look = {
            self.plate.alpha = next.acts ? 1 : 0.35
            self.spark.alpha = next.held == nil ? 0 : 1
        }
        guard window != nil, symbol != nil, !UIAccessibility.isReduceMotionEnabled else {
            glyph.image = image
            return look()
        }
        if let image, symbol != next.symbol { glyph.setSymbolImage(image, contentTransition: .replace.downUp) }
        UIView.animate(withDuration: 0.2, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState], animations: look)
        if arms { spring(from: 0.84) }
    }

    private func spring(from scale: CGFloat) {
        plate.transform = CGAffineTransform(scaleX: scale, y: scale)
        UIView.animate(
            withDuration: 0.42, delay: 0, usingSpringWithDamping: 0.52, initialSpringVelocity: 0.6,
            options: [.allowUserInteraction, .beginFromCurrentState]
        ) { self.plate.transform = .identity }
    }

    /// A button that does nothing more when it is held keeps a slow press as a press.
    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        recognizer is UILongPressGestureRecognizer ? face?.held != nil : super.gestureRecognizerShouldBegin(recognizer)
    }

    @objc private func held(_ hold: UILongPressGestureRecognizer) {
        guard hold.state == .began else { return }
        MidgarHaptics.shared.impact(.medium)
        onHold?()
    }

    override var isHighlighted: Bool {
        didSet { if isHighlighted != oldValue { plate.midgarShowsPress(isHighlighted) } }
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: -reach, dy: -reach).contains(point)
    }

    override func accessibilityActivate() -> Bool {
        guard isEnabled else { return false }
        sendActions(for: .touchUpInside)
        return true
    }
}
#endif
