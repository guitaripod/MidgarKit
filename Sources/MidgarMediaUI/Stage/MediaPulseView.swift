#if os(iOS)
import MidgarCore
import UIKit

/// A ring that breathes where the opening would be, for a system or a machine that cannot draw one. It fills as far as
/// the picture is, and keeps still for somebody who asked for less motion.
final class MediaPulseView: UIView {
    private let track = CAShapeLayer()
    private let arc = CAShapeLayer()
    private var isWorking = false

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        for ring in [track, arc] {
            ring.fillColor = nil
            ring.lineWidth = 3
            ring.lineCap = .round
            layer.addSublayer(ring)
        }
        isHidden = true
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not available") }

    func show(_ state: MediaStageState, look: MediaStageLook) {
        isHidden = !(state.isWorking && state.sketch == nil && state.picture == nil)
        track.strokeColor = look.accent.resolvedColor(with: traitCollection).withAlphaComponent(0.18).cgColor
        arc.strokeColor = look.accent.resolvedColor(with: traitCollection).cgColor
        arc.strokeEnd = CGFloat(state.progress ?? 0.28)
        guard isWorking != !isHidden else { return }
        isWorking = !isHidden
        turn()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        turn()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = min(min(bounds.width, bounds.height) * 0.5, 220)
        let room = CGRect(x: bounds.midX - side / 2, y: bounds.midY - side / 2, width: side, height: side)
        for ring in [track, arc] {
            ring.frame = room
            ring.path = UIBezierPath(ovalIn: CGRect(origin: .zero, size: room.size)).cgPath
        }
    }

    private func turn() {
        arc.removeAnimation(forKey: "turn")
        guard isWorking, window != nil, !UIAccessibility.isReduceMotionEnabled else { return }
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.byValue = CGFloat.pi * 2
        turn.duration = 2.4
        turn.repeatCount = .infinity
        turn.preferredFrameRateRange = MidgarFrameRate.drift.range(on: self)
        arc.add(turn, forKey: "turn")
    }
}
#endif
