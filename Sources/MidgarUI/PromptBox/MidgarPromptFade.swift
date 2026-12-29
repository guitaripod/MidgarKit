#if canImport(UIKit) && os(iOS)
import UIKit

/// Words that run on past an edge of a prompt box fade into it, so the box never cuts a line through its middle and the
/// edge says there is more that way.
@MainActor
final class MidgarPromptFade {
    private let mask = CAGradientLayer()
    /// Which edges fade and over what height, as last drawn. Scrolling only moves the mask with the page; the gradient
    /// is drawn again only when an edge starts or stops fading.
    private var drawn: (above: Bool, below: Bool, height: CGFloat)?

    init() {
        mask.startPoint = CGPoint(x: 0.5, y: 0)
        mask.endPoint = CGPoint(x: 0.5, y: 1)
    }

    /// `overflows` says whether the words run past the box, as its owner measured them, so a box whose words fit never
    /// asks the text view how tall they are.
    func refresh(on words: UITextView, overflows: Bool) {
        let bounds = words.bounds
        let hidden = overflows && bounds.height > 44 ? words.contentSize.height - bounds.height : 0
        let above = hidden > 1 && words.contentOffset.y > 1
        let below = hidden > 1 && words.contentOffset.y < hidden - 4
        guard above || below else {
            if words.layer.mask != nil { words.layer.mask = nil }
            drawn = nil
            return
        }
        let redraws = drawn.map { $0.above != above || $0.below != below || $0.height != bounds.height } ?? true
        if redraws || mask.frame != bounds {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            mask.frame = bounds
            if redraws {
                let clear = UIColor.clear.cgColor, solid = UIColor.black.cgColor
                mask.colors = [above ? clear : solid, solid, solid, below ? clear : solid]
                mask.locations = [0, NSNumber(value: Double(20 / bounds.height)), NSNumber(value: Double(1 - 14 / bounds.height)), 1]
                drawn = (above, below, bounds.height)
            }
            CATransaction.commit()
        }
        if words.layer.mask !== mask { words.layer.mask = mask }
    }
}
#endif
