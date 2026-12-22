import Foundation

/// Every string MidgarUI shows to people, looked up in the package's own string catalog.
enum MidgarUIStrings {
    static var settings: String {
        String(localized: "Settings", bundle: .module, comment: "Title of the settings screen")
    }

    static var restorePurchases: String {
        String(localized: "Restore Purchases", bundle: .module, comment: "Settings row that restores earlier App Store purchases")
    }

    static var purchasesRestored: String {
        String(localized: "Purchases restored", bundle: .module, comment: "Toast shown after restoring purchases finished")
    }

    static var support: String {
        String(localized: "Support", bundle: .module, comment: "Settings row that shows the support email address")
    }

    static var addressCopied: String {
        String(localized: "Address copied", bundle: .module, comment: "Toast shown after the support email address was copied")
    }

    static var copyAddress: String {
        String(localized: "Copy Address", bundle: .module, comment: "Context menu item that copies the support email address")
    }

    static var sendEmail: String {
        String(localized: "Send Email", bundle: .module, comment: "Context menu item that opens a new email to support")
    }

    static var privacyPolicy: String {
        String(localized: "Privacy Policy", bundle: .module, comment: "Settings row that opens the privacy policy")
    }

    static var rateOnAppStore: String {
        String(localized: "Rate on the App Store", bundle: .module, comment: "Settings row that opens the app's App Store page to write a review")
    }

    static var termsOfUse: String {
        String(localized: "Terms of Use", bundle: .module, comment: "Settings row that opens the terms of use")
    }

    static var version: String {
        String(localized: "Version", bundle: .module, comment: "Settings row that shows the app version and build")
    }

    static var versionCopied: String {
        String(localized: "Version copied", bundle: .module, comment: "Toast shown after the app version was copied")
    }

    static var deleteAccount: String {
        String(localized: "Delete Account", bundle: .module, comment: "Settings row that deletes the person's account")
    }

    static var deleteAccountTitle: String {
        String(localized: "Delete your account?", bundle: .module, comment: "Title of the confirmation before deleting the account")
    }

    static var deleteAccountMessage: String {
        String(
            localized: "This permanently deletes your account and its data. This cannot be undone.",
            bundle: .module,
            comment: "Message of the confirmation before deleting the account"
        )
    }

    static var on: String {
        String(localized: "On", bundle: .module, comment: "Value of a setting that is switched on")
    }

    static var off: String {
        String(localized: "Off", bundle: .module, comment: "Value of a setting that is switched off")
    }

    static var cancel: String {
        String(localized: "Cancel", bundle: .module, comment: "Button that dismisses a confirmation without doing anything")
    }

    static var copied: String {
        String(localized: "Copied", bundle: .module, comment: "Toast shown after text was copied to the clipboard")
    }

    static var failureTitle: String {
        String(localized: "Something went wrong", bundle: .module, comment: "Title of the alert shown when an action failed")
    }

    static var ok: String {
        String(localized: "OK", bundle: .module, comment: "Button that dismisses an alert")
    }

    static var linkFailed: String {
        String(localized: "The link could not be opened.", bundle: .module, comment: "Alert message when a link cannot be opened")
    }

    static var continueButton: String {
        String(localized: "Continue", bundle: .module, comment: "Button that goes to the next onboarding page or closes What's New")
    }

    static var getStarted: String {
        String(localized: "Get Started", bundle: .module, comment: "Button on the last onboarding page")
    }

    static var skip: String {
        String(localized: "Skip", bundle: .module, comment: "Button that skips the rest of onboarding")
    }

    static var back: String {
        String(localized: "Back", bundle: .module, comment: "Button that goes to the previous onboarding page")
    }

    static func pageOf(_ page: Int, _ total: Int) -> String {
        String(
            localized: "Page \(page) of \(total)",
            bundle: .module,
            comment: "Accessibility value of the onboarding page indicator"
        )
    }

    static var whatsNew: String {
        String(localized: "What's New", bundle: .module, comment: "Title of the sheet that lists the changes of the new app version")
    }

    static var usageCounts: String {
        String(localized: "Share anonymous usage counts", bundle: .module, comment: "Settings switch that lets the app send anonymous counts of how it is used")
    }

    static var usageCountsFooter: String {
        String(
            localized: "Counts only, never anything that identifies you.",
            bundle: .module,
            comment: "Footer under the usage counts switch in settings"
        )
    }

    static var sidebar: String {
        String(localized: "Sidebar", bundle: .module, comment: "Name of the button that opens the phone's sidebar, and of the sidebar itself to VoiceOver")
    }

    static var closeSidebar: String {
        close
    }

    static var close: String {
        String(localized: "Close", bundle: .module, comment: "VoiceOver label of a control that closes something: the shade beside the open sidebar, the banner with the developer's reply to a crash report")
    }

    /// What VoiceOver says of an item that needs a purchase: "Movies, with Crucible Pro".
    static func locked(_ title: String, with purchase: String) -> String {
        String(localized: "\(title), with \(purchase)", bundle: .module, comment: "VoiceOver label of a sidebar item that needs a purchase, e.g. Movies, with Crucible Pro")
    }

    /// What VoiceOver says of a sidebar item where something runs now: a song playing, an agent at work.
    static var active: String {
        String(localized: "Active", bundle: .module, comment: "VoiceOver value of a sidebar item where something runs now: a song playing, an agent at work, a download under way")
    }

    /// What VoiceOver says of an item that needs a purchase the app has not named: "Movies, locked".
    static func locked(_ title: String) -> String {
        String(localized: "\(title), locked", bundle: .module, comment: "VoiceOver label of a sidebar item that needs a purchase, e.g. Movies, locked")
    }
    static var crashReportReceived: String {
        String(localized: "I got your crash report", bundle: .module, comment: "Title of a banner from the app's developer, speaking in the first person, after the app crashed and its anonymous crash report reached the developer")
    }

    static var freezeReportReceived: String {
        String(localized: "I got your freeze report", bundle: .module, comment: "Title of a banner from the app's developer, speaking in the first person, after the app froze and its anonymous report reached the developer")
    }

    static var sorryCrashed: String {
        String(localized: "Sorry the app crashed. I'm working on a fix.", bundle: .module, comment: "Message of the developer's banner after a crash report arrived; first person, the developer is fixing it")
    }

    static var sorryFroze: String {
        String(localized: "Sorry the app froze. I'm working on a fix.", bundle: .module, comment: "Message of the developer's banner after a report of the app freezing arrived; first person, the developer is fixing it")
    }

    static var fixedInThisVersion: String {
        String(localized: "Fixed in this version", bundle: .module, comment: "Title of the developer's banner when the version of the app the person now runs fixes the crash or freeze they reported")
    }

    static func fixedInVersion(_ version: String) -> String {
        String(localized: "Fixed in version \(version)", bundle: .module, comment: "Title of the developer's banner when an update on the App Store fixes the crash or freeze the person reported; the placeholder is a version number such as 2.3.1")
    }

    static var crashFixedThanks: String {
        String(localized: "The crash you ran into is fixed. Thanks for your patience.", bundle: .module, comment: "Message of the developer's banner when the version the person runs fixes the crash they reported")
    }

    static var freezeFixedThanks: String {
        String(localized: "The freeze you ran into is fixed. Thanks for your patience.", bundle: .module, comment: "Message of the developer's banner when the version the person runs fixes the freeze they reported")
    }

    static var crashFixedUpdate: String {
        String(localized: "The crash you ran into is fixed. Update to get the fix.", bundle: .module, comment: "Message of the developer's banner when an update on the App Store fixes the crash the person reported; a button beside it opens the App Store")
    }

    static var freezeFixedUpdate: String {
        String(localized: "The freeze you ran into is fixed. Update to get the fix.", bundle: .module, comment: "Message of the developer's banner when an update on the App Store fixes the freeze the person reported; a button beside it opens the App Store")
    }

    static var update: String {
        String(localized: "Update", bundle: .module, comment: "Button on the developer's crash reply banner that opens the app's App Store page to install the update with the fix")
    }

    static var tellWhatHappened: String {
        String(localized: "Tell Me What Happened", bundle: .module, comment: "Button on the developer's crash reply banner. The developer speaks: it opens a screen where the person can write to them what they were doing when the app crashed or froze")
    }
}
