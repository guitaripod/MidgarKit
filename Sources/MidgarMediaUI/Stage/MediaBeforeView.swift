#if os(iOS)
import MidgarCore
import MidgarMedia
import MidgarUI
import UIKit

/// The picture something was made from, laid over what came of it for as long as somebody looks.
final class MediaBeforeView: UIView {
    private let picture = UIImageView()
    private let ground = UIView()
    private let label = MidgarGlass.effectView(fallback: .systemThinMaterialDark)
    private let name = UILabel()

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        alpha = 0
        picture.contentMode = .scaleAspectFit
        picture.accessibilityIgnoresInvertColors = true
        name.text = MediaWords.original
        name.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 13, weight: .semibold), maximumPointSize: 26)
        name.textColor = .white
        label.contentView.addSubview(name)
        label.clipsToBounds = true
        [ground, picture, label].forEach(addSubview)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not available") }

    func take(_ image: UIImage?, ground color: UIColor) {
        picture.image = image
        ground.backgroundColor = color
        if image == nil { show(false, animated: false) }
    }

    func show(_ isShown: Bool, animated: Bool = true) {
        layer.glide("opacity", to: Float(isShown ? 1 : 0), in: animated && window != nil ? 0.14 : 0)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        ground.frame = bounds
        picture.frame = bounds
        let size = name.sizeThatFits(bounds.size)
        let height = size.height + 12
        label.frame = CGRect(x: bounds.midX - size.width / 2 - 14, y: 14, width: size.width + 28, height: height)
        label.layer.cornerRadius = height / 2
        name.frame = label.contentView.bounds.insetBy(dx: 14, dy: 6)
    }
}

/// Looking back at what a picture was made from: held down, or asked for by name with VoiceOver and Switch Control,
/// which have no finger to leave on it.
extension MediaStageView {
    private static let glance = 3.0

    func offerBefore(_ state: MediaStageState) {
        let original = state.face == .finished && !state.overlayVisible ? state.before : nil
        before.take(original, ground: look.ground)
        accessibilityCustomActions = original == nil
            ? nil
            : [UIAccessibilityCustomAction(name: MediaWords.showOriginal) { [weak self] _ in
                self?.glanceBack()
                return true
            }]
    }

    @objc func lookedBack(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            before.show(true)
            haptics.play(MediaPortalTouch.step(0.2), as: .step, heaviest: 0)
        case .ended, .cancelled, .failed: before.show(false)
        default: break
        }
    }

    private func glanceBack() {
        before.show(true)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.glance) { [weak self] in self?.before.show(false) }
    }
}
#endif
