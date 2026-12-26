#if canImport(UIKit) && (os(iOS) || os(visionOS))
import UIKit

/// A control that sends `.primaryActionTriggered` when a touch lifts inside it, as `UIButton` does. A plain
/// `UIControl` sends only touch events for a tap, so an action added for its primary action would never run under a
/// finger, a pointer's click or VoiceOver's double tap, which all arrive as a touch lifting inside it.
@MainActor
package class MidgarTapControl: UIControl {
    package override init(frame: CGRect) {
        super.init(frame: frame)
        addAction(UIAction { [weak self] _ in self?.sendActions(for: .primaryActionTriggered) }, for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
#endif
