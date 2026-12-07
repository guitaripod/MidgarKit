#if canImport(UIKit) && os(iOS)
import UIKit

/// Holds the display at its single fastest rate while the panel moves. A spring that names no rate is shown at 48, 60
/// or 80 Hz on a ProMotion iPhone, and a range settles on 80 as soon as anything else animates; one rate asked for
/// outright is given (memory `promotion-single-rate-display-link`). At rest it holds no link at all.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarPace {
    private var link: CADisplayLink?

    /// Whether the panel is moving, in a hand or on a spring.
    func keep(_ moving: Bool, on screen: UIScreen?) {
        guard moving else {
            link?.invalidate()
            link = nil
            return
        }
        guard link == nil else { return }
        let rate = Float(screen?.maximumFramesPerSecond ?? 60)
        let link = CADisplayLink(target: MidgarSidebarPaceTick(owner: self), selector: #selector(MidgarSidebarPaceTick.tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
        link.add(to: .main, forMode: .common)
        self.link = link
    }
}

/// The display link's target, which holds the pace weakly and ends the link once the pace is gone, so a sidebar that
/// goes away mid-flight leaves nothing running.
@available(iOS 17.0, *)
@MainActor
private final class MidgarSidebarPaceTick: NSObject {
    weak var owner: MidgarSidebarPace?

    init(owner: MidgarSidebarPace) {
        self.owner = owner
    }

    @objc func tick(_ link: CADisplayLink) {
        guard owner == nil else { return }
        link.invalidate()
    }
}
#endif
