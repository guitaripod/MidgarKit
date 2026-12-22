import MidgarCommerce
import MidgarCore
import SwiftUI

@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
extension View {
    /// Counts this purchase screen as shown, once for each time it is presented (``MidgarPaywallMoments/noteShown(placement:center:)``), with where the person came from.
    package func midgarPaywallShown(from placement: MidgarSignal.Placement, center: NotificationCenter = .default) -> some View {
        modifier(MidgarPaywallShown(placement: placement, center: center))
    }
}

@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
private struct MidgarPaywallShown: ViewModifier {
    let placement: MidgarSignal.Placement
    let center: NotificationCenter
    @State private var isCounted = false

    /// A view appears again when a sheet over it closes or a page above it is popped, which is not another showing.
    func body(content: Content) -> some View {
        content.onAppear {
            guard !isCounted else { return }
            isCounted = true
            MidgarPaywallMoments.noteShown(placement: placement, center: center)
        }
    }
}
