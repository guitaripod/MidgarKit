import Foundation

/// Every word the bug board shows. The board speaks as Marcus, in the first person; what the person says is on the buttons.
enum BoardStrings {
    static func text(_ key: String.LocalizationValue, _ comment: StaticString) -> String {
        String(localized: key, bundle: .module, comment: comment)
    }
}

// MARK: - The ways in

extension BoardStrings {
    static var reportBug: String {
        text("Report a Bug", "Settings row, Help menu item and Home Screen quick action that open the bug board, where people write to the app's developer")
    }

    static var reportProblem: String {
        text("Report a Problem", "The same as Report a Bug, in an app about nature in which a bug is an insect")
    }

    static var answered: String {
        text("Answered", "Beside Report a Bug in an app's menu or sidebar, once the developer or his helper answered something the person wrote")
    }

    static var screenshotQuestion: String {
        text("Something wrong here?", "Title of a small banner the app's developer shows after the person took a screenshot of the app")
    }

    static var screenshotOffer: String {
        text("Send me this screenshot and I'll look into it.", "Under Something wrong here?, spoken by the app's developer")
    }

    static var showMarcus: String {
        text("Show Marcus", "Button that opens the bug board with the screenshot just taken; Marcus is the app's developer")
    }
}

// MARK: - The first screen

extension BoardStrings {
    static var whatIsBuggingYou: String {
        text("What's bugging you?", "Large friendly title of the bug board, a pun on bug; translate it as a warm short question about what bothers the person")
    }

    static var whatWentWrong: String {
        text("What went wrong?", "Large friendly title of the bug board in an app in which a bug is an insect")
    }

    static func intro(_ app: String) -> String {
        text("I'm Marcus, and I make \(app). Tell me in your own words. I read every one and answer when I can.", "Under the title of the bug board; the placeholder is the app's name")
    }

    static func introForGrownUps(_ app: String) -> String {
        text("I'm Marcus, and I make \(app). Tell me in your own words. I read every one. Open this screen again in a few days to see my answer.", "Under the title of the bug board in a children's app, read by a parent; the placeholder is the app's name")
    }

    static var itCrashed: String {
        text("It crashed", "A one-tap beginning of a report: the app closed by itself or froze")
    }

    static var itLooksWrong: String {
        text("It looks wrong", "A one-tap beginning of a report: something on screen looks broken")
    }

    static var itIsSlow: String {
        text("It's slow", "A one-tap beginning of a report: the app is slow")
    }

    static var somethingIsMissing: String {
        text("Something's missing", "A one-tap beginning of a report: the person misses something in the app or something of theirs is gone")
    }

    static var anIdea: String {
        text("I have an idea", "A one-tap beginning of a message with a suggestion")
    }

    static var whatHappened: String {
        text("What happened?", "Placeholder of the text field in which the person writes a report")
    }

    static var whatWereYouDoing: String {
        text("What were you doing when it crashed?", "Placeholder of the text field after the person tapped It crashed")
    }

    static var whatLooksWrong: String {
        text("What looks wrong? A screenshot helps.", "Placeholder of the text field after the person tapped It looks wrong")
    }

    static var whatIsWrongInThePicture: String {
        text("What's wrong in this picture?", "Placeholder of the text field after the person came with a screenshot")
    }

    static var whatTakesTooLong: String {
        text("What takes too long?", "Placeholder of the text field after the person tapped It's slow")
    }

    static var whatIsMissing: String {
        text("What is missing?", "Placeholder of the text field after the person tapped Something's missing")
    }

    static var whatWouldYouChange: String {
        text("What would you change?", "Placeholder of the text field after the person tapped I have an idea")
    }

    static var comesAlong: String {
        text("Your app version and device come along, so you don't have to look them up.", "Small print under the beginnings of a report")
    }

    static var comesAlongForGrownUps: String {
        text("The app's version and your system's come along, and nothing else.", "Small print under the beginnings of a report in a children's app")
    }

    static var seeWhatGoesAlong: String {
        text("See What Goes Along", "Button that lists the facts sent with a report, such as the app version and the device")
    }

    static var yourConversations: String {
        text("Your Conversations", "Title over the list of what the person wrote to the developer before")
    }

    static var showAll: String {
        text("Show All", "Button under a shortened list")
    }

    static var alreadyKnown: String {
        text("I Already Know About These", "Title over a list of known bugs, spoken by the app's developer")
    }

    static var alreadyKnownNote: String {
        text("If one of these happens to you, choose Me Too. It tells me what to fix first.", "Under the list of known bugs, spoken by the app's developer")
    }

    static var meToo: String {
        text("Me Too", "Button beside a known bug: it happens to this person as well")
    }

    static func meTooAbout(_ bug: String) -> String {
        text("Me Too: \(bug)", "VoiceOver and Voice Control label of the Me Too button; the placeholder is the known bug")
    }

    static var offlineHome: String {
        text("There's no connection right now. Write anyway, it goes out by itself.", "At the top of the bug board while the device is offline")
    }

    static var unreachableHome: String {
        text("My board can't be reached right now. Write anyway, it goes out by itself.", "At the top of the bug board while its service does not answer")
    }

    static var closedHome: String {
        text("This board is closed for you.", "Shown to someone whose messages the developer stopped taking")
    }
}

// MARK: - Writing

extension BoardStrings {
    static var yourMessage: String {
        text("Your Message", "VoiceOver label of the text field in which the person writes")
    }

    static var addPicture: String {
        text("Add a Picture", "Button beside the text field that opens the photo library")
    }

    static var chooseFile: String {
        text("Choose a Picture", "Title of the Mac's file dialog for adding a picture to a message")
    }

    static var pastePicture: String {
        text("Paste Picture", "Menu item that adds the picture on the clipboard to the message")
    }

    static var removePicture: String {
        text("Remove Picture", "Button on a small picture that takes it out of the message")
    }

    static var markUpPicture: String {
        text("Draw on the Picture", "Button that opens a picture so the person can circle what is wrong")
    }

    static func picture(_ number: Int, of count: Int) -> String {
        text("Picture \(number) of \(count)", "VoiceOver label of a picture in a message")
    }

    static var send: String {
        text("Send", "Button that sends the message")
    }

    static func charactersLeft(_ count: Int) -> String {
        text("\(count) left", "Counter under the text field: how many more characters fit; the placeholder is a number")
    }

    static func charactersTooMany(_ count: Int) -> String {
        text("\(count) too many", "Counter under the text field when the text is too long; the placeholder is a number of characters")
    }

    static var fourPicturesAtMost: String {
        text("A message holds four pictures at most.", "Shown when the person tries to add a fifth picture")
    }

    static var noRoomForPictures: String {
        text("This conversation holds no more pictures.", "Shown when the person tries to add a picture to a conversation that has twelve")
    }

    static var unreadablePicture: String {
        text("I can't open this picture. Try another one.", "Shown when a picture could not be read")
    }
}

// MARK: - A conversation

extension BoardStrings {
    static var yourReport: String {
        text("Your Report", "Title of the screen with one conversation between the person and the developer")
    }

    static var you: String {
        text("You", "VoiceOver: who wrote a message, here the person themself")
    }

    static var marcus: String {
        text("Marcus", "The name of the app's developer over his messages; keep it")
    }

    static var helperName: String {
        text("Marcus's Helper · AI", "The name over messages written by the developer's AI helper")
    }

    static func said(_ author: String, _ words: String) -> String {
        text("\(author): \(words)", "A message in a list or read aloud: who wrote it, then the words")
    }

    static var writeMore: String {
        text("Write more", "Placeholder of the text field in a conversation")
    }

    static var yourAnswer: String {
        text("Your answer", "Placeholder of the text field after the developer or his helper asked something")
    }

    static var anythingElse: String {
        text("Anything else?", "Placeholder of the text field in a conversation that is finished")
    }

    static var translated: String {
        text("Translated", "Small print under a message that was translated into the person's language")
    }

    static var showOriginal: String {
        text("Show Original", "Shows a translated message in the language it was written in")
    }

    static var showTranslation: String {
        text("Show Translation", "Shows the translated message again")
    }

    static var copy: String {
        text("Copy", "Copies a message")
    }

    static var openPicture: String {
        text("Open Picture", "VoiceOver action that shows a picture of a message large")
    }

    static var readingYourWords: String {
        text("Reading what you wrote", "Shown while the developer's AI helper prepares an answer")
    }

    static var update: String {
        text("Update", "Button that opens the app's App Store page, where the version with the fix is")
    }
}

// MARK: - Answering and reacting

extension BoardStrings {
    static var reply: String {
        text("Reply", "Answers one certain message of the conversation; a verb")
    }

    static var cancelReply: String {
        text("Cancel Reply", "VoiceOver: the button that takes away the message the person was about to answer")
    }

    static func answers(_ message: String) -> String {
        text("In reply to \(message)", "VoiceOver: which message a message answers; the placeholder is who wrote it and its words")
    }

    static var react: String {
        text("React", "Puts a small picture such as a heart on a message; a verb")
    }

    static var removeReaction: String {
        text("Remove Reaction", "Takes the heart or other small picture off a message again")
    }

    static func marcusReacted(_ emoji: String) -> String {
        text("Marcus reacted with \(emoji)", "VoiceOver: what the app's developer put on the person's message; the placeholder is an emoji")
    }

    static func youReacted(_ emoji: String) -> String {
        text("You reacted with \(emoji)", "VoiceOver: what the person put on a message; the placeholder is an emoji")
    }

    static var readByMarcus: String {
        text("Read by Marcus", "Small print under the person's newest message, once the app's developer has read it")
    }

    static var edited: String {
        text("Edited", "Small print under a message the developer changed after sending it")
    }

    static var newMessages: String {
        text("New", "Over the first message the person has not read yet, in the middle of a line across the conversation")
    }

    static var marcusIsWriting: String {
        text("Marcus is writing", "Shown while the app's developer is typing an answer")
    }

    static var goToLatest: String {
        text("Go to Latest", "VoiceOver: the button that scrolls to the end of the conversation")
    }

    static var photoLibrary: String {
        text("Photo Library", "Chooses pictures from the photo library")
    }

    static var filesApp: String {
        text("Files", "Chooses pictures from the Files app; use the app's name as Apple writes it")
    }
}

// MARK: - The card in Settings

extension BoardStrings {
    static var cardOffer: String {
        text("Bugs, questions, ideas: write to me and I'll answer right here.", "What a screen reader adds after the name of the card that opens the bug board, Report a Bug; spoken by the app's developer")
    }

    static var writeToMe: String {
        text("Write to Me", "Under Report a Bug on the card in Settings and in the app's sidebar that opens the bug board, where people write to the app's developer")
    }

    static var readAnswer: String {
        text("Read Answer", "The same line on the narrow card once the developer answered")
    }
}

// MARK: - The card beside it

extension BoardStrings {
    static var rateTheApp: String {
        text("Rate the App", "Title of the card beside Report a Bug at the top of Settings, half the page wide, that opens the app's review sheet on the App Store; as short as the language allows")
    }

    /// Under the title: where the stars go. Apple's name for the store is the same in every language.
    static let appStore = "App Store"
}

// MARK: - What the board says happened

extension BoardStrings {
    static var received: String {
        text("It's with me now. Thank you!", "Said by the developer right after a report arrived")
    }

    static var working: String {
        text("I'm on it.", "Said by the developer once he works on the report")
    }

    static var fixed: String {
        text("It's fixed.", "Said by the developer when no version is named")
    }

    static func fixedHere(_ version: String) -> String {
        text("It's fixed in \(version), the version you have.", "Said by the developer; the placeholder is a version number")
    }

    static func fixedOnTheStore(_ version: String) -> String {
        text("It's fixed in \(version). The update is on the App Store.", "Said by the developer; the placeholder is a version number")
    }

    static func fixedSoon(_ version: String) -> String {
        text("It's fixed, and the fix comes with \(version).", "Said by the developer; the placeholder is the number of the next version")
    }

    static var known: String {
        text("Others told me about this too. It's on my list.", "Said by the developer")
    }

    static var stuck: String {
        text("I haven't found it yet. Whatever else you remember helps.", "Said by the developer when he cannot find the bug from what is written so far")
    }

    static var declined: String {
        text("I'm leaving this as it is. Thank you for telling me.", "Said by the developer when he decided against a change")
    }

    static var solved: String {
        text("You say it's gone. Good to hear!", "Said by the developer after the person tapped It's Gone")
    }

    static var reopened: String {
        text("You say it still happens. I'll look again.", "Said by the developer after the person tapped Still Happening or wrote again")
    }

    static func reopenedIn(_ version: String) -> String {
        text("You say it still happens in \(version). I'll look again.", "Said by the developer after the person tapped Still Happening; the placeholder is a version number")
    }

    static var helperAway: String {
        text("My helper can't answer right now, so I will.", "Said by the developer about his AI helper")
    }

    static var helperRest: String {
        text("My helper answered you a lot today. I'll take it from here.", "Said by the developer about his AI helper")
    }
}

// MARK: - Where a conversation stands, in a list

extension BoardStrings {
    static var statusWithMarcus: String {
        text("With Marcus", "In the list of conversations: the developer has it and has not answered yet")
    }

    static var statusOnItsWay: String {
        text("On its way", "In the list of conversations: the message has not left the device yet")
    }

    static var statusNotSent: String {
        text("Not sent", "In the list of conversations: the message could not be sent")
    }

    static var statusWorking: String {
        text("Marcus is on it", "In the list of conversations")
    }

    static var statusFixed: String {
        text("Fixed", "In the lists of conversations and known bugs")
    }

    static func statusFixedIn(_ version: String) -> String {
        text("Fixed in \(version)", "In the lists of conversations and known bugs; the placeholder is a version number")
    }

    static func statusFixedSoon(_ version: String) -> String {
        text("Fixed, coming with \(version)", "In the lists of conversations and known bugs; the placeholder is the number of the next version")
    }

    static var statusKnown: String {
        text("On my list", "In the lists of conversations and known bugs, spoken by the developer")
    }

    static var statusStuck: String {
        text("I need to know more", "In the list of conversations, spoken by the developer")
    }

    static var statusSolved: String {
        text("Gone", "In the list of conversations: the person said the bug is gone")
    }

    static var statusRead: String {
        text("Read", "In the list of conversations: the developer read it and leaves things as they are")
    }

    static var unread: String {
        text("New answer", "VoiceOver: a conversation has something the person has not seen")
    }
}

// MARK: - What keeps a message

extension BoardStrings {
    static var sending: String {
        text("Sending", "Under a message that is on its way")
    }

    static var waitsForConnection: String {
        text("No connection. It goes out by itself.", "Under a message that waits on the device")
    }

    static var waitsForBoard: String {
        text("My board can't be reached. It goes out by itself.", "Under a message that waits on the device")
    }

    static var waitsForTomorrow: String {
        text("That was a lot for one day. This one goes out tomorrow.", "Under a message that waits because the person wrote as much as one day takes")
    }

    static var refusedGone: String {
        text("This conversation was deleted, so I didn't get this.", "Under a message that could not be delivered")
    }

    static var refusedBlocked: String {
        text("This board is closed for you.", "Under a message that could not be delivered")
    }

    static var refusedUnacceptable: String {
        text("This didn't go through.", "Under a message the service would not take")
    }

    static var refusedNameless: String {
        text("I couldn't answer you on this device. Please try again later.", "Under a message from a device that cannot prove who is writing, spoken by the app's developer")
    }

    static var refusedFull: String {
        text("This conversation is full.", "Under a message that found no room in the conversation")
    }

    static var tryAgain: String {
        text("Try Again", "Button under a message that could not be sent, and on a screen that could not load")
    }

    static var startNewConversation: String {
        text("Start a New Conversation", "Button that sends a refused message as the beginning of a new conversation")
    }

    static var cannotRead: String {
        text("I can't get this conversation right now.", "Shown when a conversation could not be loaded")
    }
}

// MARK: - The helper

extension BoardStrings {
    static var wantAnAnswer: String {
        text("Want an answer right away?", "Title of a card that offers the developer's AI helper after the person sent a report")
    }

    static var helperOffer: String {
        text("My helper can look at this in seconds. It's Claude, an AI by Anthropic, and it gets what you write and attach here and what goes along with it. I read everything myself either way.", "Asks for consent to let an AI read the conversation, spoken by the developer")
    }

    static var helperAge: String {
        text("If you're under 13, ask a grown-up first.", "Under the offer of the AI helper")
    }

    static var helperYes: String {
        text("Yes, Help Me Now", "The person lets the AI helper read the conversation")
    }

    static var helperNo: String {
        text("No, I'll Wait for Marcus", "The person does not want an AI to read the conversation")
    }

    static var letHelperAnswer: String {
        text("Let the Helper Answer", "Menu item with a tick: whether the AI helper may read and answer what the person writes")
    }
}

// MARK: - Whether it is gone

extension BoardStrings {
    static var isItGone: String {
        text("Is it gone?", "Asks whether the bug no longer happens in the version with the fix")
    }

    static var itIsGone: String {
        text("It's Gone", "Button: the bug no longer happens")
    }

    static var stillHappening: String {
        text("Still Happening", "Button: the bug still happens")
    }

    static var didNotGetThrough: String {
        text("That didn't get through. Try again in a moment.", "Shown when a tap could not be delivered")
    }
}

// MARK: - Deleting

extension BoardStrings {
    static var deleteConversation: String {
        text("Delete Conversation", "Menu item")
    }

    static var deleteQuestion: String {
        text("Delete this conversation?", "Title of the question before a conversation is deleted")
    }

    static var deleteConsequence: String {
        text("It goes from this device and from my board, pictures included, and can't be brought back.", "Under Delete this conversation?, spoken by the developer")
    }

    static var delete: String {
        text("Delete", "Button")
    }

    static var cancel: String {
        text("Cancel", "Button")
    }

    static var back: String {
        text("Back", "Button that goes back to the first screen of the bug board")
    }

    static var more: String {
        text("More", "VoiceOver label of the button that opens a conversation's menu")
    }

    static var okay: String {
        text("OK", "Button that closes a message")
    }
}

// MARK: - What goes along

extension BoardStrings {
    static var whatGoesAlong: String {
        text("What Goes Along", "Title of the list of facts sent with a report")
    }

    static var whatWentAlong: String {
        text("What Went Along", "Title of the list of facts that were sent with a report")
    }

    static var goesAlongNote: String {
        text("This comes with your report, so you don't have to look it up. Your name, your address and what you keep in the app stay with you.", "Under the title of the list of facts sent with a report, spoken by the developer")
    }

    static var whereItGoes: String {
        text("Where It Goes", "Title over a short text about where a report is kept")
    }

    static var whereItGoesNote: String {
        text("Your words and pictures are kept on my server in the EU, and I work through them on GitHub. They are gone when you delete the conversation, or a year after the last thing that happened in it.", "Says where a report is kept and for how long, spoken by the developer")
    }

    static var whereItGoesForGrownUps: String {
        text("Your words are kept on my server in the EU, and only I read them. They are gone when you delete the conversation, or 90 days after the last thing that happened in it.", "Says where a report from a children's app is kept and for how long, spoken by the developer")
    }

    static var helperReadsToo: String {
        text("My helper, Claude by Anthropic, reads them too, because you said yes.", "Added to the text about where a report goes for someone who lets the AI helper answer")
    }

    static var privacyPolicy: String {
        text("Privacy Policy", "Link")
    }

    static var factApp: String {
        text("App Version", "A fact sent with a report")
    }

    static var factSource: String {
        text("App From", "A fact sent with a report: whether the app came from the App Store or TestFlight")
    }

    static var factDevelopment: String {
        text("Development", "A copy of the app that came from neither the App Store nor TestFlight")
    }

    static var factSystem: String {
        text("System", "A fact sent with a report: the operating system and its version")
    }

    static var factDevice: String {
        text("Device", "A fact sent with a report: the kind of device")
    }

    static var factLanguage: String {
        text("Language", "A fact sent with a report")
    }

    static var factTextSize: String {
        text("Text Size", "A fact sent with a report")
    }

    static var factAccessibility: String {
        text("Accessibility", "A fact sent with a report: the accessibility features in use")
    }

    static var factConnection: String {
        text("Connection", "A fact sent with a report: Wi-Fi, mobile data or none")
    }

    static var factLowPower: String {
        text("Low Power Mode", "A fact sent with a report")
    }

    static var factPlan: String {
        text("Purchase", "A fact sent with a report: what the person bought in the app")
    }

    static var planEnded: String {
        text("Ended", "Beside Purchase in the list of facts: what the person had bought is over, such as a subscription that ran out")
    }

    static var factStarter: String {
        text("You Chose", "A fact sent with a report: the beginning the person tapped, such as It's slow")
    }

    static var factDoor: String {
        text("Opened From", "A fact sent with a report: from where the person came to this page, such as Settings or a screenshot")
    }

    static var doorSettings: String {
        text("Settings", "Beside Opened From in the list of facts: the person came from the app's settings")
    }

    static var doorScreenshot: String {
        text("Screenshot", "Beside Opened From in the list of facts: the person came from the question the app asks after a screenshot")
    }

    static var doorCrash: String {
        text("Message After a Crash", "Beside Opened From in the list of facts: the person came from the message the app shows after it crashed")
    }

    static var doorHomeScreen: String {
        text("Home Screen", "Beside Opened From in the list of facts: the person touched and held the app's icon; use the name Apple gives the Home Screen in this language")
    }

    static var doorHelpMenu: String {
        text("Help Menu", "Beside Opened From in the list of facts: the person came from the Mac's Help menu; use the name Apple gives it in this language")
    }

    static var doorAnswer: String {
        text("Answer", "Beside Opened From in the list of facts: the person came from an answer to an earlier report")
    }

    static var factCrash: String {
        text("Crash Report", "A fact sent with a report: the number of the crash the person came from")
    }

    static var on: String {
        text("On", "A feature is switched on")
    }

    static var assistVoiceOver: String {
        text("VoiceOver", "Name of an accessibility feature; use the name Apple gives it in this language")
    }

    static var assistSwitchControl: String {
        text("Switch Control", "Name of an accessibility feature; use the name Apple gives it in this language")
    }

    static var assistReduceMotion: String {
        text("Reduce Motion", "Name of an accessibility feature; use the name Apple gives it in this language")
    }

    static var assistReduceTransparency: String {
        text("Reduce Transparency", "Name of an accessibility feature; use the name Apple gives it in this language")
    }

    static var assistIncreaseContrast: String {
        text("Increase Contrast", "Name of an accessibility feature; use the name Apple gives it in this language")
    }

    static var assistBoldText: String {
        text("Bold Text", "Name of an accessibility feature; use the name Apple gives it in this language")
    }

    static var assistInvertColors: String {
        text("Invert Colors", "Name of an accessibility feature; use the name Apple gives it in this language")
    }

    static var connectionWiFi: String {
        text("Wi-Fi", "How the device is connected")
    }

    static var connectionCellular: String {
        text("Mobile Data", "How the device is connected")
    }

    static var connectionCable: String {
        text("Cable", "How the device is connected: by an Ethernet cable")
    }

    static var connectionNone: String {
        text("None", "How the device is connected: not at all")
    }

    static var connectionOther: String {
        text("Other", "How the device is connected: in some other way")
    }

    static func lowData(_ connection: String) -> String {
        text("\(connection), Low Data Mode", "How the device is connected, while Low Data Mode is on; the placeholder is Wi-Fi or Mobile Data")
    }
}

// MARK: - News outside the board

extension BoardStrings {
    static var marcusAnswered: String {
        text("Marcus answered", "Title of a banner in the app when the developer answered what the person wrote")
    }

    static var helperAnswered: String {
        text("There's an answer for you", "Title of a banner in the app when the AI helper answered what the person wrote")
    }

    static var newsFixedHere: String {
        text("It's fixed in this version", "Title of a banner in the app about something the person reported")
    }

    static func newsFixedOnTheStore(_ version: String) -> String {
        text("It's fixed in version \(version)", "Title of a banner in the app about something the person reported; an update has the fix")
    }

    static func newsFixedSoon(_ version: String) -> String {
        text("It's fixed, coming with version \(version)", "Title of a banner in the app about something the person reported")
    }

    static var newsKnown: String {
        text("It's on my list", "Title of a banner in the app about something the person reported, spoken by the developer")
    }

    static var newsStuck: String {
        text("I need to know a little more", "Title of a banner in the app about something the person reported, spoken by the developer")
    }

    static var newsRead: String {
        text("I read what you wrote", "Title of a banner in the app about something the person wrote, spoken by the developer")
    }

    static func youWrote(_ words: String) -> String {
        text("You wrote: “\(words)”", "Under the title of a banner: how the person's own report began")
    }

    static var readIt: String {
        text("Read It", "Button on a banner that opens the conversation")
    }
}

// MARK: - Apple TV

extension BoardStrings {
    static var sendAsItIs: String {
        text("Send It Like This", "Button on Apple TV that sends a report without more words")
    }

    static var dictateNote: String {
        text("Hold the microphone button on your remote to speak instead of typing.", "Hint on Apple TV beside the text field")
    }
}
