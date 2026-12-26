# MidgarBoardUI

The bug board: a place in every app where a person tells me in their own words what goes wrong, and hears back in the same conversation, from my helper within seconds when they want that, and from me. Behind the screens stands `MidgarBoard` (its README), and behind that the service in `services/board`. How the whole thing works is in `docs/bug-board.md`, why in D70.

## Put it into an app

One line at launch, after the app's Midgar ID is set up, and at the top of Settings, right under the Midgar apps card, the board's card with the rating's beside it:

```swift
MidgarBugBoard.install(client: account, plan: { await store.purchaseSummary })
```

```swift
let cards = UIStackView(arrangedSubviews: [MidgarEntryView(config: portal), MidgarFeedbackView(appStoreID: "6705124497")])
cards.axis = .vertical
cards.spacing = 12
```

`MidgarFeedbackView` is a view in UIKit and AppKit; `MidgarFeedbackCards` is the same for a list built with SwiftUI. It holds two low cards of equal width, one under the other at the accessibility text sizes: *Report a Bug*, to me, and *Rate the App*, which opens the App Store on its Write a Review sheet. Both are there for everyone, and nothing is asked first. The board's card keeps itself up to date: it invites, and says so once I have answered. An app with a parental gate in front says with `openBoard:` and `openRating:` what a tap does instead. `MidgarSettingsViewController` takes the portal's card and this as `portalCards`.

The board's card also comes alone, as `MidgarBugBoardEntryView` and, for SwiftUI and Apple TV, which has no page to write a review on, `MidgarBugBoardEntryCard`. `style: .compact` is the one of plain Liquid Glass, for a place where something goes on behind it.

An app with a sidebar puts the glass card at its foot, so the board is one tap away from everywhere:

```swift
sidebar.bottomBarView = MidgarBugBoard.sidebarFoot()
```

A sidebar of an app's own takes `MidgarBugBoard.sidebarFoot(over: list)` instead and pins it over the list's end: glass needs something behind it, so the list goes on there and comes to rest above the card. The list's bottom is the foot's to pin: it ends by the card's lower edge, so no row peeks out under it.

The iPhone's `MidgarSidebar` takes `MidgarBugBoard.sidebarItem()` in any section, stands the same card at the panel's foot with the list going on behind it, and the app gives a chosen item to `open(sidebarItem:)`. Whatever text sends somebody to the card names `MidgarBugBoard.callToAction`, so the two never disagree. There is no email row beside it: the chat is the one way to reach me from inside an app.

The board wears what the app calls its own look: `MidgarTheme.install(_:)` at launch, and again whenever that look changes. An app that never does it gets a board in the kit's indigo.

`client` is the app's `MidgarHTTPClient` whose requests carry the Midgar ID. `name` is what the app calls itself, for one whose icon carries only a short form of that. `plan` says what the person bought: the store's `purchaseSummary`, or the app's own word for it. A settings screen of another make draws the row itself from `MidgarBugBoard.title`, `symbolName` and `detail`, redraws it on `MidgarBugBoard.didChange` and calls `MidgarBugBoard.open()`; a row with room for a line under its title takes `invitation` there.

On iPhone and iPad the scene delegate hands the Home Screen quick action over, cold and warm. iOS shows four, the Info.plist's first, so the app has at most three of its own:

```swift
func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
    …
    MidgarBugBoard.handle(connectionOptions)
}

func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
    completionHandler(MidgarBugBoard.handle(shortcutItem))
}
```

The board opened this way waits until the app has something on screen, and comes back by itself, with what was written in it, when the app changes its window's root view controller underneath it.

On the Mac the item in the Help menu comes by itself, when the app has set `NSApp.helpMenu`.

An app that does not reach Midgar's services, such as one under test, installs nothing; the card is drawn and a tap on it does nothing.

| Parameter | For |
| --- | --- |
| `wording: .problem` | An app in which a bug is an insect (Living Dex): the board says problem |
| `audience: .grownUps` | A Kids Category app (Master of Flags). The app opens the board only behind its parental gate. That board takes words only, sends the app's version and the system and nothing else, has no helper, shows no banner, and links nowhere. `handle` leaves its quick action to the app, which asks `isQuickAction(_:)`, puts its parental gate up and then calls `open()` |
| `privacyPolicy:` | An app whose policy is not on midgarcorp.cc |

## Ways in

Each needs one tap, and none asks for anything the app knows already.

| Way | When |
| --- | --- |
| The card at the top of Settings, and the glass one at the foot of a sidebar | Always. It says so while there is an answer to read |
| A small question after a screenshot | The person took a screenshot of the app: *Something wrong here?* It asks at most once in two weeks, and after two refusals in a row not for ninety days |
| *Tell Me What Happened* on the crash banner | The app crashed and I got the report; the two are joined by the crash's number |
| Home Screen quick action | A long press on the app's icon. It invites with a ladybug in flight (`scripts/draw_quick_action.swift` draws it), and says who answered while there is an answer to read, which a tap then opens |
| Help menu | On the Mac |
| *Marcus answered* | A banner in the app, once for each answer, that opens the conversation |

From the screenshot, the crash and the quick action the keyboard is up at once. From Settings it is not, because there the person may want to read. It goes away with a tap beside the field or, on an iPad, on the app around the board, with a drag that takes it down under the finger, with a pull on the field itself, and with VoiceOver's escape gesture. While it is up, pulling the board down puts it away first; the next pull closes the board. The first screen moves up just enough to keep the beginnings in sight above the field, and back afterwards unless the person scrolled.

A conversation and *What Goes Along* are left with the system's own swipe back. UIKit turns it off while a navigation controller has a delegate that answers for transitions, so `BoardSheet` has one only while a conversation just begun fades in.

## What a person sees

The first screen asks one question, offers five beginnings (*It crashed*, *It looks wrong*, *It's slow*, *Something's missing*, *I have an idea*) and one text field. A tap on a beginning is enough to send. Under it stand the person's conversations and the bugs I know about, each with *Me Too*. What goes along (version, device, language and the like) can be read before anything is sent, and nothing is asked.

After sending, the ladybug flies off with the report and the conversation opens. A card offers the helper once; the answer holds until the person takes it back in the conversation's menu. An answer can be pulled aside to reply to it, tapped twice for a heart, and held for the other reactions, a copy or the words as they were written. Links open, and what I write in bold, italic or code is drawn so. *Seen*, *Typing* and *Edited* say what they say. A picture can be drawn on before it goes; more can be pasted or dropped. Every message says what keeps it: no connection, a full day, a conversation that is gone.

## How it is built

| Folder | Holds |
| --- | --- |
| `Entry` | The two cards at the top of Settings (`MidgarEntryTile` is what they share), the glass form and the sidebar's item |
| `Facade` | `MidgarBugBoard`, and what looks after the board while the app runs |
| `Shared` | Everything two platforms would otherwise say twice: the words (`BoardStrings`), what is said about each state (`BoardVoice`), the ladybug and her meadow, the rating's star, the rows of a conversation |
| `Phone` | iPhone, iPad and Apple Vision, in UIKit |
| `Mac` | The Mac's own window, in AppKit |
| `TV` | Apple TV, in SwiftUI, where the focus engine asks for it |

The board wears the app's theme: `MidgarTheme.board` takes `MidgarTheme.current` and makes every colour of it that stands for words readable on the theme's own backgrounds, 4.5 to 1, or 7 to 1 with Increase Contrast. Only the ladybug's red and the leaf's green are its own.

### Long conversations

On iPhone and iPad a page holds what the person is about to see. It opens with the newest eight items (`BoardReach`), takes in one older one in every frame until two screens of them are ready above (`BoardPace`), and lets go of them once it holds more than 120 and the person is at its end. The rows lie in a pile (`BoardPile`) and not in a stack view, where every row hangs on the page's width and on the rows above it, so that Auto Layout weighs all of them again for each new one. An older row gets a place above zero and the pile looks at its rows from there, as a scroll view does, so none of the others move.

The numbers behind that, from an iPhone XS: during a scroll the work falls to the slow cores, where one message takes about 8 ms. Five at a time held a scroll up for two or three frames; one at a time keeps 60 frames a second through two hundred messages. The Mac and Apple TV build the whole conversation, which they do in time.

## Accessibility

- Every word grows with the text size, to the largest one; at the accessibility sizes rows stack and nothing is cut or broken inside a word. `LayoutTests` and `PhoneTests` measure it at 320, 393 and 744 points.
- VoiceOver reads a message as one sentence with who said it, new messages are spoken as they arrive, and what a long press offers is in the actions rotor. The Mac's tree holds words and controls only.
- Voice Control names, Switch Control order, full keyboard access and Command-Return work on every page. Return makes a new line.
- With Reduce Motion the ladybug stays where she is and things fade. With Reduce Transparency glass turns solid.
- Right-to-left languages mirror the page, and each message runs the way its own words do.

## Languages

`Resources/Localizable.xcstrings` holds every string in 26 languages. A new string goes into `BoardStrings.swift` with a comment that says where it stands and who says it, and into the catalog in every language; `StringsTests` fails until both agree.

## Tests

`swift test --filter MidgarBoardUITests` on a Mac draws the Mac's pages and walks them by keyboard. The phone's pages need the simulator: `xcodebuild test -scheme MidgarKit-Package -destination 'platform=iOS Simulator,id=<udid>' -only-testing:MidgarBoardUITests`. `MIDGAR_SNAPSHOT_DIR` (with `TEST_RUNNER_` before it for xcodebuild) keeps the pictures.
