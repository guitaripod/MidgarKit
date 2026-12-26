#if canImport(UIKit) && os(iOS)
import UIKit

/// What the sidebar and the offers tell each other. The sidebar knows nothing of campaigns: it says that the tier on show
/// wears one, asks who answers a tap on it, and asks for the pictures a campaign brings. `MidgarOffersUI` fills this in the
/// first time a tier wears a campaign.
@MainActor
package enum MidgarSidebarOffers {
    /// Starts the key of a picture that comes from the campaign and not from the app. The rest of the key is its address.
    package static let artPrefix = "midgar-offer:"

    /// The crown is in sight, wearing the campaign with this id.
    package static var shown: ((String) -> Void)?
    /// The crown was tapped. True means the tap has been answered and the app is not asked to open its plans.
    package static var opened: ((String) -> Bool)?
    /// The campaign's picture at an address.
    package static var picture: ((String) async -> UIImage?)?
}
#endif
