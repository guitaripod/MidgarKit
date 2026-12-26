#if canImport(QuartzCore) && !os(watchOS)
import QuartzCore
#if canImport(UIKit)
import UIKit

/// The kind of view a frame rate can be asked for on.
public typealias MidgarFrameRateView = UIView
#elseif canImport(AppKit)
import AppKit

/// The kind of view a frame rate can be asked for on.
public typealias MidgarFrameRateView = NSView
#endif

public extension CAFrameRateRange {
    /// One rate and nothing around it, for a render loop that works out its own from the scene or the heat. Everything else
    /// names a ``MidgarFrameRate``.
    static func single(_ hertz: Float) -> CAFrameRateRange {
        CAFrameRateRange(minimum: hertz, maximum: hertz, preferred: hertz)
    }
}

public extension MidgarFrameRate {
    /// What to hand `preferredFrameRateRange` on a display whose fastest rate is known, as on a render thread that cannot
    /// ask a view.
    func range(fastest: Float) -> CAFrameRateRange {
        .single(hertz(fastest: fastest))
    }

    /// What to hand `preferredFrameRateRange`, for the display that shows `view`.
    @MainActor
    func range(on view: MidgarFrameRateView? = nil) -> CAFrameRateRange {
        range(fastest: Self.fastest(on: view))
    }

    /// What to hand a Metal or SceneKit view's `preferredFramesPerSecond`, where zero is the display's fastest as well.
    @MainActor
    func framesPerSecond(on view: MidgarFrameRateView? = nil) -> Int {
        Int(hertz(fastest: Self.fastest(on: view)))
    }

    /// The fastest rate of the display that shows `view`. With no view in a window it is the main display's, and on a Mac the
    /// fastest attached one's, because a window can stand on any of them and a slower display shows what it can.
    @MainActor
    static func fastest(on view: MidgarFrameRateView? = nil) -> Float {
        #if os(visionOS)
        return 90
        #elseif canImport(UIKit)
        return Float((view?.window?.windowScene?.screen ?? UIScreen.main).maximumFramesPerSecond)
        #else
        return Float(view?.window?.screen?.maximumFramesPerSecond ?? NSScreen.screens.map(\.maximumFramesPerSecond).max() ?? 60)
        #endif
    }
}
#endif
