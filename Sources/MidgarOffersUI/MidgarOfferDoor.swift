import Foundation
import MidgarOffers
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Where a tap on an offer leads.
@MainActor
package enum MidgarOfferDoor {
    /// Opens a page itself and answers true. A deal that sells something answers false, since the app shows its plans.
    package static func opens(_ offer: MidgarOffer) -> Bool {
        guard case .link(let url) = offer.deal else {
            return false
        }
        #if canImport(UIKit)
        UIApplication.shared.open(url)
        #elseif canImport(AppKit)
        NSWorkspace.shared.open(url)
        #endif
        return true
    }
}
