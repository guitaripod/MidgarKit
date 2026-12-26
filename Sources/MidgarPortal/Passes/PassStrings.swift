import Foundation
import MidgarOffers

/// Every word about passes, looked up in the package's own string catalog.
enum PassStrings {
    static var title: String {
        String(localized: "Pass it on", bundle: .module, comment: "Title of the page where an owner of the app lends it to friends")
    }

    static func toGive(_ count: Int) -> String {
        String(localized: "\(count) passes to give", bundle: .module, comment: "Headline above the owner's passes: how many they can still send to friends")
    }

    static func comesWith(_ count: Int) -> String {
        String(localized: "It comes with \(count) passes", bundle: .module, comment: "Headline right after someone bought the app: how many friends they can lend it to")
    }

    static func left(_ count: Int) -> String {
        String(localized: "\(count) to give", bundle: .module, comment: "Short line beside Pass it on in a menu: how many passes the owner still has")
    }

    static var allOut: String {
        String(localized: "Your passes are all out", bundle: .module, comment: "Headline when the owner has sent every pass")
    }

    static func promise(_ app: String, for days: String) -> String {
        String(localized: "A friend gets \(app) for \(days), with everything open. If they keep it, you pick one of my apps to keep.", bundle: .module, comment: "How passes work; the first placeholder is the app's name, the second a length of time such as 30 days")
    }

    static func kept(_ friends: Int) -> String {
        String(localized: "\(friends) friends kept it", bundle: .module, comment: "Under the ring of light: how many friends bought the app after their month")
    }

    static var send: String {
        String(localized: "Send a Pass", bundle: .module, comment: "Button that makes a pass for a friend and opens the share sheet")
    }

    static var pick: String {
        String(localized: "Pick an App", bundle: .module, comment: "Button and page title: a friend kept the app, so its owner may choose an app to keep")
    }

    static var aFriend: String {
        String(localized: "A friend", bundle: .module, comment: "Name of a pass the owner wrote no name on")
    }

    static var sendAgain: String {
        String(localized: "Send Again", bundle: .module, comment: "Action on a pass nobody has opened: shares the same link once more")
    }

    static var takeBack: String {
        String(localized: "Take Back", bundle: .module, comment: "Action on a pass nobody has opened: makes its link stop working and returns the pass to the owner")
    }

    // MARK: Where a pass is

    static var isWaiting: String {
        String(localized: "Not opened yet", bundle: .module, comment: "State of a pass that was sent and that the friend has not opened")
    }

    static func isTheirs(until day: String) -> String {
        String(localized: "Theirs until \(day)", bundle: .module, comment: "State of a pass a friend is using; the placeholder is a date")
    }

    static var isOver: String {
        String(localized: "Their month is over", bundle: .module, comment: "State of a pass whose friend has used up their month and has not bought the app")
    }

    static func isKept(until day: String) -> String {
        String(localized: "They kept it. You can pick an app on \(day)", bundle: .module, comment: "State of a pass whose friend bought the app; the placeholder is the date from which the owner may choose an app")
    }

    static var isReady: String {
        String(localized: "They kept it. Pick an app", bundle: .module, comment: "State of a pass whose friend bought the app, once the owner may choose an app")
    }

    static func isPicked(_ app: String) -> String {
        String(localized: "They kept it. You picked \(app)", bundle: .module, comment: "State of a pass the owner got an app for; the placeholder is that app's name")
    }

    static var isBack: String {
        String(localized: "Came back to you", bundle: .module, comment: "State of a pass nobody opened, or that was taken back")
    }

    static var isEnded: String {
        String(localized: "Ended", bundle: .module, comment: "State of a pass that ended without a purchase a long time ago")
    }

    // MARK: Sending

    static var whoFor: String {
        String(localized: "Who is it for?", bundle: .module, comment: "Title of the page before a pass is sent, above a field for the friend's name")
    }

    static var name: String {
        String(localized: "Name", bundle: .module, comment: "Placeholder of the field for the friend's name")
    }

    static var onlyYou: String {
        String(localized: "Only you see this name, on this device.", bundle: .module, comment: "Under the field for the friend's name")
    }

    static var yourName: String {
        String(localized: "Your name", bundle: .module, comment: "Placeholder of the field for the owner's own name")
    }

    static var theyRead: String {
        String(localized: "Your friend reads it when they open the pass.", bundle: .module, comment: "Under the field for the owner's own name")
    }

    static var include: String {
        String(localized: "Include a pass", bundle: .module, comment: "Switch beside a picture the owner is about to share: sends a pass for the app along with it")
    }

    static func firstToOpen(_ app: String, for days: String) -> String {
        String(localized: "Whoever opens it first gets \(app) for \(days).", bundle: .module, comment: "Under the switch that sends a pass along with a picture; the first placeholder is the app's name, the second a length of time such as 30 days")
    }

    static func lent(_ app: String, for days: String) -> String {
        String(localized: "\(app) for \(days)", bundle: .module, comment: "Title of the link in the share sheet; the first placeholder is the app's name, the second a length of time such as 30 days")
    }

    // MARK: The friend

    static func isLending(_ giver: String, _ app: String) -> String {
        String(localized: "\(giver) is lending you \(app)", bundle: .module, comment: "Headline a friend sees when they open a pass; the first placeholder is the giver's name, the second the app's")
    }

    static func someoneIsLending(_ app: String) -> String {
        String(localized: "A friend is lending you \(app)", bundle: .module, comment: "Headline a friend sees when they open a pass without the giver's name; the placeholder is the app's name")
    }

    static func everythingIsOpen(for days: String) -> String {
        String(localized: "Everything in it is open for \(days). No payment, and nothing to cancel.", bundle: .module, comment: "What a pass gives; the placeholder is a length of time such as 30 days")
    }

    static func gets(_ giver: String) -> String {
        String(localized: "If you keep it afterwards, \(giver) gets an app too.", bundle: .module, comment: "Tells the friend openly that the giver is rewarded when they buy; the placeholder is the giver's name")
    }

    static var friendGets: String {
        String(localized: "If you keep it afterwards, your friend gets an app too.", bundle: .module, comment: "Tells the friend openly that the giver is rewarded when they buy")
    }

    static var start: String {
        String(localized: "Start", bundle: .module, comment: "Button that starts the friend's month with the app")
    }

    static var notNow: String {
        String(localized: "Not Now", bundle: .module, comment: "Button that puts a pass or an offer aside")
    }

    static var done: String {
        String(localized: "Done", bundle: .module, comment: "Button that closes a page once everything is finished")
    }

    static func isYours(until day: String) -> String {
        String(localized: "It is yours until \(day)", bundle: .module, comment: "Headline after a friend started their month; the placeholder is a date")
    }

    // MARK: Picking

    static func hasKept(_ friend: String, _ app: String) -> String {
        String(localized: "\(friend) kept \(app). One of these is yours now, for good.", bundle: .module, comment: "Above the apps an owner may choose from; the first placeholder is the friend's name, the second the app they bought")
    }

    static func friendHasKept(_ app: String) -> String {
        String(localized: "Your friend kept \(app). One of these is yours now, for good.", bundle: .module, comment: "Above the apps an owner may choose from; the placeholder is the app the friend bought")
    }

    static func take(_ app: String) -> String {
        String(localized: "Take \(app)", bundle: .module, comment: "Button that chooses an app as a reward; the placeholder is the app's name")
    }

    static func nowYours(_ app: String) -> String {
        String(localized: "\(app) is yours", bundle: .module, comment: "Headline after an app was chosen as a reward")
    }

    static var yoursEverywhere: String {
        String(localized: "Everything in it is open, for good. Get it, and it knows you.", bundle: .module, comment: "Under the headline after an app was chosen as a reward: the app will recognise its new owner once installed")
    }

    static var appStore: String {
        String(localized: "View in the App Store", bundle: .module, comment: "Button that opens an app's page in the App Store")
    }

    // MARK: What can go wrong

    static func problem(_ problem: MidgarPassProblem, app: String) -> String {
        switch problem {
        case .notLending:
            String(localized: "Passes are taking a break. Try again another day.", bundle: .module, comment: "Passes are switched off right now")
        case .notYours:
            String(localized: "Passes come with owning \(app).", bundle: .module, comment: "The person has no passes because they have not bought the app")
        case .noneLeft:
            allOut
        case .alreadyUsed:
            String(localized: "Someone has opened this pass already.", bundle: .module, comment: "A pass link works for one person")
        case .gone:
            String(localized: "This pass has gone back to your friend. Ask them to send it again.", bundle: .module, comment: "The pass was taken back or nobody opened it in time")
        case .own:
            String(localized: "This is your own pass. Send it to a friend.", bundle: .module, comment: "The owner opened their own link")
        case .otherApp:
            String(localized: "This pass is for another app.", bundle: .module, comment: "The link belongs to another app")
        case .alreadyHad:
            String(localized: "You have had \(app) before, so this pass stays good for someone new.", bundle: .module, comment: "The friend had the paid tier once, so the pass is not used up")
        case .alreadyYours:
            String(localized: "You have that one. Pick another.", bundle: .module, comment: "The owner chose a reward they already own")
        case .notADevice:
            String(localized: "This device could not be checked. Try again in a minute.", bundle: .module, comment: "Apple's device check failed")
        case .offline:
            String(localized: "You seem to be offline. Try again when you are connected.", bundle: .module, comment: "No network")
        case .trouble:
            String(localized: "That did not work. Try again in a minute.", bundle: .module, comment: "An error on our side")
        }
    }
}
