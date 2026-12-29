import CoreGraphics
import MidgarCore
import QuartzCore
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// The turn of the app in the middle. Its steps lie on a sheet as `WHIRL` in `tools/icons/build.py` renders them: half a
/// turn, row by row. Both faces of an icon carry its drawing, so after half a turn it stands as it did at the start.
/// Turning only moves a window over the sheet and runs in the render server, so it costs the app no frame.
enum PortalTurn {
    static let steps = 72
    static let across = 9
    static let seconds: TimeInterval = 1.6
    static let key = "turn"

    /// Where on the sheet a step lies, in the sheet's unit square, whose origin is at the bottom on a Mac.
    static func place(of step: Int, flipsY: Bool) -> CGRect {
        let step = (step % steps + steps) % steps
        let size = CGSize(width: 1 / CGFloat(across), height: 1 / CGFloat(steps / across))
        let down = CGFloat(step / across) * size.height
        return CGRect(x: CGFloat(step % across) * size.width, y: flipsY ? 1 - down - size.height : down, width: size.width, height: size.height)
    }

    /// When each step begins, from 0 to 1, slow at both ends, with the end of the last one behind them.
    static var times: [Double] {
        [0] + (1...steps).map { time(at: (Double($0) - 0.5) / Double(steps)) } + [1]
    }

    /// When a share of the way is done by something that starts and ends slowly.
    private static func time(at share: Double) -> Double {
        share < 0.5 ? cbrt(share / 4) : 1 - cbrt(2 - 2 * share) / 2
    }

    @MainActor static func animation(flipsY: Bool) -> CAKeyframeAnimation {
        let turn = CAKeyframeAnimation(keyPath: "contentsRect")
        turn.calculationMode = .discrete
        turn.values = (0...steps).map { step in
            let place = place(of: step, flipsY: flipsY)
            #if canImport(UIKit)
            return NSValue(cgRect: place)
            #else
            return NSValue(rect: place)
            #endif
        }
        turn.keyTimes = times.map { NSNumber(value: $0) }
        turn.duration = seconds
        turn.preferredFrameRateRange = MidgarFrameRate.motion.range()
        return turn
    }
}
