import Foundation
import MidgarOffers

/// Every word about gifts that is not a campaign's or a pass's, looked up in the package's own string catalog.
enum GiftStrings {
    static func give(for price: String) -> String {
        String(localized: "Give for \(price)", bundle: .module, comment: "Button that buys the app for a friend; the placeholder is the price")
    }

    static var youGave: String {
        String(localized: "Gifts you gave", bundle: .module, comment: "Title of the list of gifts the person bought for friends")
    }

    static func notOpened(_ count: Int) -> String {
        String(localized: "\(count) not opened yet", bundle: .module, comment: "Under Gifts you gave: how many of the gifts nobody has opened")
    }

    static var allOpened: String {
        String(localized: "All of them were opened", bundle: .module, comment: "Under Gifts you gave: every friend has opened their gift")
    }

    static var whoFor: String {
        String(localized: "Who is the gift for?", bundle: .module, comment: "Title of the page before a gift is bought, above a field for the friend's name")
    }

    static var linkStays: String {
        String(localized: "One payment. The link stays good until your friend opens it.", bundle: .module, comment: "Under the button that buys the app for a friend")
    }

    static var theyRead: String {
        String(localized: "Your friend reads it when they open the gift.", bundle: .module, comment: "Under the field for the giver's own name")
    }

    static func sent(_ app: String) -> String {
        String(localized: "\(app), a gift for you", bundle: .module, comment: "Title of the link in the share sheet, read by the friend who gets it; the placeholder is the app's name")
    }

    // MARK: Where a gift is

    static var isWaiting: String {
        String(localized: "Waiting to be opened", bundle: .module, comment: "State of a gift whose link was sent and that nobody has opened")
    }

    static func isOpened(on day: String) -> String {
        String(localized: "Opened on \(day)", bundle: .module, comment: "State of a gift the friend has opened; the placeholder is a date")
    }

    static var isRefunded: String {
        String(localized: "Paid back to you", bundle: .module, comment: "State of a gift whose price the App Store returned to the giver")
    }

    static func from(_ giver: String) -> String {
        String(localized: "From \(giver)", bundle: .module, comment: "Name of a gift the person received; the placeholder is the giver's name")
    }

    static var fromAFriend: String {
        String(localized: "From a friend", bundle: .module, comment: "Name of a gift the person received, when the giver's name is not known")
    }

    static func isYours(since day: String) -> String {
        String(localized: "Yours since \(day)", bundle: .module, comment: "State of a gift the person received; the placeholder is a date")
    }

    // MARK: The friend

    static func gave(_ giver: String, _ app: String) -> String {
        String(localized: "\(giver) gave you \(app)", bundle: .module, comment: "Headline a friend sees when they open a gift; the first placeholder is the giver's name, the second the app's")
    }

    static func someoneGave(_ app: String) -> String {
        String(localized: "A friend gave you \(app)", bundle: .module, comment: "Headline a friend sees when they open a gift without the giver's name; the placeholder is the app's name")
    }

    static var everythingIsYours: String {
        String(localized: "Everything in it is yours, for good. No payment, and nothing to cancel.", bundle: .module, comment: "What a gift gives")
    }

    static var open: String {
        String(localized: "Open the Gift", bundle: .module, comment: "Button that accepts a gift, after which the app is theirs")
    }

    static var isOpen: String {
        String(localized: "Everything in it is open, for good.", bundle: .module, comment: "Under the headline after a gift was accepted")
    }

    static var stillPays: String {
        String(localized: "You pay for a subscription now, and it goes on until you cancel it. Open the gift first, then cancel.", bundle: .module, comment: "Shown to someone who subscribes to the app and is given it for good")
    }

    static var cancelNow: String {
        String(localized: "Your subscription goes on until you cancel it. You do not need it any more.", bundle: .module, comment: "After a subscriber accepted the app as a gift")
    }

    static var subscriptions: String {
        String(localized: "Manage Subscription", bundle: .module, comment: "Button that opens the App Store's page where a subscription can be cancelled")
    }

    // MARK: What can go wrong

    static func problem(_ problem: MidgarGiftProblem, app: String) -> String {
        switch problem {
        case .cancelled:
            ""
        case .waitsForApproval:
            String(localized: "The payment waits for approval. You find the gift here once it went through.", bundle: .module, comment: "Ask to Buy: a parent has to approve the purchase of a gift")
        case .isOnItsWay:
            String(localized: "It is paid for. The link shows up here in a moment.", bundle: .module, comment: "The gift was bought and its link is not ready yet")
        case .alreadyUsed:
            String(localized: "Someone has opened this gift already.", bundle: .module, comment: "A gift link works for one person")
        case .gone:
            String(localized: "This gift does not open anything any more. Ask your friend about it.", bundle: .module, comment: "The gift was refunded, or the link is wrong")
        case .own:
            String(localized: "This is the gift you bought. Send it to a friend.", bundle: .module, comment: "The giver opened their own link")
        case .isTheirs:
            String(localized: "You have opened this gift. It is yours.", bundle: .module, comment: "The friend opened the same link a second time")
        case .otherApp:
            String(localized: "This gift is for another app.", bundle: .module, comment: "The link belongs to another app")
        case .alreadyHad:
            String(localized: "You have \(app) for good already, so this gift stays good for someone else.", bundle: .module, comment: "The friend owns the app, so the gift is not used up; the placeholder is the app's name")
        case .offline:
            PassStrings.problem(.offline, app: app)
        case .trouble:
            PassStrings.problem(.trouble, app: app)
        }
    }
}
