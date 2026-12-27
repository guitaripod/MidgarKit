#if os(iOS)
import UIKit

/// Lays views out one after another in the direction the language reads, and on the next line where the first is full.
final class MediaFlowView: UIView {
    private let gap: CGFloat = 8
    private var measured: (width: CGFloat, height: CGFloat) = (0, 0)

    /// No part is smaller than this. A button measures itself by its words alone, whatever its constraints say.
    var least = CGSize(width: 44, height: 44)

    var parts: [UIView] = [] {
        didSet {
            oldValue.forEach { $0.removeFromSuperview() }
            parts.forEach(addSubview)
            measured = (0, 0)
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }

    private func arrange(in width: CGFloat) -> (frames: [CGRect], height: CGFloat) {
        var frames: [CGRect] = []
        var (x, y, tallest) = (CGFloat(0), CGFloat(0), CGFloat(0))
        for part in parts {
            var size = part.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
            if size.width > width {
                size = part.systemLayoutSizeFitting(
                    CGSize(width: width, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
            }
            size = CGSize(width: max(size.width, least.width), height: max(size.height, least.height))
            if x > 0, x + size.width > width + 0.5 { (x, y, tallest) = (0, y + tallest + gap, 0) }
            frames.append(CGRect(x: x, y: y, width: size.width, height: size.height))
            x += size.width + gap
            tallest = max(tallest, size.height)
        }
        return (frames, y + tallest)
    }

    override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: measured.height) }

    override func layoutSubviews() {
        super.layoutSubviews()
        let (frames, height) = arrange(in: bounds.width)
        let isMirrored = effectiveUserInterfaceLayoutDirection == .rightToLeft
        for (part, frame) in zip(parts, frames) {
            part.frame = isMirrored ? CGRect(x: bounds.width - frame.maxX, y: frame.minY, width: frame.width, height: frame.height) : frame
        }
        guard measured.width != bounds.width || abs(measured.height - height) > 0.5 else { return }
        measured = (bounds.width, height)
        invalidateIntrinsicContentSize()
    }

    /// The parts are another size: somebody reads at another one now.
    func remeasure() {
        measured = (0, measured.height)
        setNeedsLayout()
    }
}
#endif
