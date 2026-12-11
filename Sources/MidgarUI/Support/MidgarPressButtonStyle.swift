import SwiftUI

/// `MidgarPress` for a SwiftUI button: its label sinks a little while held and springs back on release, stays still
/// under Reduce Motion, and lifts under an iPad pointer.
public struct MidgarPressButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        MidgarPressLabel(configuration: configuration)
    }
}

extension ButtonStyle where Self == MidgarPressButtonStyle {
    /// A button whose label sinks while held and springs back, the press every Midgar card gives.
    public static var midgarPress: MidgarPressButtonStyle { MidgarPressButtonStyle() }
}

/// The pressed label, reading Reduce Motion from the environment.
private struct MidgarPressLabel: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? MidgarPress.pressedScale : 1)
            .animation(spring, value: configuration.isPressed)
            .midgarPointerLift()
    }

    /// A firm sink on the way down and a little bounce on the way back.
    private var spring: Animation {
        configuration.isPressed
            ? .interactiveSpring(response: 0.18, dampingFraction: 1)
            : .interactiveSpring(response: 0.42, dampingFraction: 0.55)
    }
}

extension View {
    /// The system's pointer lift where there is a pointer to lift under, nothing elsewhere.
    @ViewBuilder
    fileprivate func midgarPointerLift() -> some View {
        #if os(iOS) || os(visionOS)
        hoverEffect(.lift)
        #else
        self
        #endif
    }
}
