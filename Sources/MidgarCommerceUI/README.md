# MidgarCommerceUI

The paywall parts of every Midgar app (roadmap P2.08), on top of MidgarCommerce and MidgarUI. SwiftUI and UIKit, Apple platforms only (iOS 17, macOS 14, tvOS 17, visionOS 1; the package floor is lower, so every type is `@available`).

```swift
MidgarPaywall(
    groupID: "21345678",
    store: store,
    placement: .settings,
    links: MidgarPaywallLinks(termsOfUse: termsURL, privacyPolicy: privacyURL),
    title: "Go Pro",
    subtitle: "Everything unlocked.",
    systemImage: "sparkles"
) { event in
    if event.isSuccess { dismiss() }
}
```

## The plan paywall

`MidgarPlanPaywall` is the paywall of the tuned apps (roadmap P2.19, matched to Solar Beam's): one plan picker for auto-renewable subscriptions and a one-time product, on the plain StoreKit API instead of `SubscriptionStoreView`. The app passes a `MidgarPlanPaywallConfiguration` (the product ids in display order, the Terms and Privacy links, a `MidgarPaywallHero` with the title, subtitle, symbol or image and benefit rows, and optionally the featured plan and an accent).

```swift
MidgarPlanPaywall(
    configuration: MidgarPlanPaywallConfiguration(
        productIDs: [yearly, monthly, lifetime],
        links: MidgarPaywallLinks(termsOfUse: termsURL, privacyPolicy: privacyURL),
        hero: MidgarPaywallHero(
            title: "Go Pro",
            subtitle: "Everything unlocked.",
            artwork: .symbol("sparkles"),
            features: [MidgarPaywallFeature(symbol: "photo.stack", title: "The full library")]
        ),
        accent: MidgarColor(hex: 0x2A9D8F)
    ),
    store: store,
    placement: .feature
) { event in
    if event.isSuccess { dismiss() }
}
```

UIKit apps use `MidgarPaywallViewController(plans:store:placement:completion:)`.

Every purchase screen here takes the `placement` it was opened from and counts itself as shown with it, once for each time it is presented (`paywall.view`), so an app does not call `MidgarPaywallMoments.noteShown(placement:)` for them.

- **Plans and captions.** A product that is an auto-renewable subscription is sold as a subscription, any other as a one-time purchase. Every caption comes from `StoreProduct.price` and the storefront's currency and locale: `Save 33%` on a plan longer than a month against the monthly plan (whole percent, plain rounding), `Just $3.33 a month, billed yearly`, and `2 years of Yearly costs $79.98. Lifetime is $79.99 and never renews.` (the years round down to a half year, so the line understates what the subscription costs, and it needs the lifetime price to be at least one and a half yearly prices). Without a monthly plan there is no saving; without a yearly plan or a currency there is no comparison. Nothing is a constant.
- **Trial timeline.** `MidgarTrialTimeline` (public, usable alone) shows today, the reminder day and the day billing starts for a free trial that `MidgarTrialPolicy` presents, so only to a customer StoreKit says may use it. The reminder step is shown only when `promisesTrialReminder` is true (the default; set it false when the app posts no reminder) and never on tvOS. The button reads `Try 1 week free` for such a plan and `Continue` otherwise.
- **Layout.** The content scrolls above a pinned purchase bar (the selected plan's offer line, the button and the 3.1.2 footer), in a safe-area inset with an opaque background, so nothing runs behind the offer line or the button. With 700 points of width or more and a window wider than tall (an iPad or Mac window in landscape, an unfolded iPhone Duo, a TV) the pitch and the purchase sit in two columns, the pitch at the top; the size the paywall is given decides, so Split View and resized windows follow, and a tall window such as an iPad in portrait or a Mac sheet keeps one comfortable column, as does an accessibility text size (except on a TV). A window under 800 points tall (an iPhone sheet, the Duo's displays) pins only the footer links and moves the auto-renew terms to the end of the content, and an accessibility text size moves the terms and the links there too. The button is Liquid Glass in the accent on iOS, macOS and tvOS 26 and later, bordered-prominent before that and on visionOS. On tvOS the selection follows the focus, the focused plan is lifted with a bright border, the timeline and the legal text sit under the pitch (tvOS cannot open web pages, so Terms and Privacy show their addresses), and a press moves focus to the button. visionOS draws the paywall on materials over the window's glass, with 60 point plan rows and a hover effect; its purchase bar is part of the window, not an ornament.
- **Folds.** On an iPhone Duo (iOS 27.1) the paywall reads the fold from the reserved regions on every layout pass. A horizontal fold that is active (the laptop pose) gives the pitch the region above it, fading out at the fold, and the plans, button and legal text the base below; a vertical fold (book pose, or flat on the inner display) puts the pitch and the purchase on its two sides with the fold between them. Elsewhere the width alone decides.
- **Look.** The purchase button's label is black on a light accent and white on a dark one. `backdrop` draws a gradient behind the whole paywall, the pinned bar included. On visionOS the window's glass is the background and the bar is a system bar. The footer links wrap into two rows before they stack.
- **Names, notes and extras.** `planNames` replaces the store's display names in the picker and the comparison caption, `oneTimeNote` adds an app sentence to the one-time offer line, and a yearly plan with no saving to state and no trial is badged `Best value`. `MidgarPaywallArtwork.picture(symbol:load:)` shows a symbol that becomes a lightly blurred picture once the app's loader returns one. `MidgarPaywallArtwork.stage(MidgarPaywallStage(look:cards:))` puts the shared Metal hero (MidgarStage, `MidgarHero`) at the top instead: the app gives a `MidgarHeroLook` and a loader for its cards, the hero pulses when the chosen plan changes and celebrates when a purchase goes through, and the paywall reports the success once the celebration has been seen (`MidgarHero.celebrationWorthWatching`, at once under Reduce Motion). It holds its frame while it has scrolled out of sight. `offersCodeRedemption` adds Redeem Code to the footer (the App Store sheet, `MidgarPaywallEvent.redeemed` when a purchase arrived through it). `ownsPurchaseOutsideStore` lets an app say a restore that found nothing in the store still has something to restore, such as a paid-up-front earlier version. `MidgarPlanPaywall(dismiss:)` adds a Not now button for tvOS. `phoneHandoff` (a `MidgarPhoneHandoff`: an address and three localized lines) gives a TV paywall a second way to buy: a QR code pinned under the pitch, which the customer scans to buy on the iPhone with Face ID; the features then sit in a two-column grid under a lower hero so the pitch fits beside it. While it is up the paywall watches the store (`MidgarPhoneHandoffSchedule`: `MidgarStore.refreshOnDevice()` every 3 seconds, the full refresh every 30, for 20 minutes, beside the store's own `Transaction.updates`), and when one of its products arrives the code gives way to the `arrived` line, the hero celebrates and the app hears `.restored` 2.5 seconds later, once. There is no separate event for it: to the app a purchase made elsewhere is a restore. Other platforms ignore it. Return buys on a Mac, and success and failure give haptic feedback. VoiceOver reads each plan as name, price, badge, then its detail lines. Restore failures arrive as `MidgarPaywallEvent.restoreFailed`, not `failed`.
- **The tour.** Give each `MidgarPaywallFeature` the id of the hero card that shows it (`card:`), hang the cards in the order of the benefits, and the paywall tours them (`MidgarPaywallHero.isTour`). In one column the hero's hand moves from benefit to benefit and one line under the headline names the card in front (a tap moves on), up to three plans stand side by side as tiles right under it with the chosen plan's lines below, the purchase button states the price (`Continue · $19.99/year`; a plan with an introductory offer keeps its own title and offer line), and the full list of benefits follows the plans, where a tap on a row scrolls back up and brings its card. In two columns the rows stay beside the hero, the row of the card in front is marked, a tap brings its card and the button states the price too. An accessibility text size and more than three plans keep the list of plan cards. Seen on the iPhone XS with Solar Beam: hero, headline, the line, three plans with prices and the priced button in the first screenful. No new words: the line is the benefit's own title and the button is made of strings the catalog already has.
- **Purchases.** The selected plan is bought with the `\.purchase` action through `MidgarStore.purchase(_:showing:)`, which gives it the Midgar ID as `appAccountToken`, for subscriptions and the one-time product alike, so verification, the report queue, the counts and the entitlements are those of `MidgarStore.purchase(_:)`, and visionOS needs no scene. Restore runs `MidgarStore.restore()`. Outcomes arrive as `MidgarPaywallEvent`.

## Languages

The string catalog carries English and ar, da, de, el, es, fi, fr, he, hi, id, is, it, ja, ko, nb, nl, pl, pt-BR, ru, sv, th, tr, vi, zh-Hans and zh-Hant, every language a Midgar app with a plan paywall ships (Psybeam's 26 since 2026-12-20), so a paywall in any of them is fully translated. The comparison line takes the plural form of its number of years in each language's plural categories (Polish has rok, lata and lat; Arabic all six), and a half year reads as a fraction. Other languages fall back to English. Add a locale to the catalog before an app ships it.

## Parts

- `MidgarPlanPaywall`, `MidgarPlanPaywallConfiguration`, `MidgarPaywallHero`, `MidgarPaywallFeature`, `MidgarPaywallArtwork` and `MidgarTrialTimeline`: the plan paywall above.
- `MidgarPaywall`: a subscription group on `SubscriptionStoreView`, themed from `MidgarTheme`. StoreKit draws the plans, prices, periods and the offer text for an eligible customer.
- `MidgarStorefront`: one-time products on `StoreView`, each drawn as a `MidgarPlanCard`.
- `MidgarPlanCard` and `MidgarPlanProductViewStyle`: the card (title, price and period, detail, badge, selected and purchased states) and the `ProductViewStyle` that gives any `StoreView` or `ProductView` that face.
- `MidgarPaywallScreen` and `MidgarPaywallConfiguration`: one entry point for either kind.
- `MidgarPaywallViewController`: the UIKit host, a view controller around a `UIHostingController` that calls its completion once with `.purchased`, `.restored` or `.dismissed`.
- `.midgarPurchases(store:onEvent:)`: the modifier that makes the purchases of any StoreKit view below it belong to the store.

## Guideline 3.1.2

The footer is outside the scrolling StoreKit view and always present: each plan's price and period (from StoreKit, with the introductory offer from `MidgarTrialPolicy` when the customer is eligible), the auto-renew terms, Terms of Use and Privacy Policy links the app passes in, and Restore Purchases. StoreKit's own Restore and policy buttons are hidden so there is one of each. The storefront for one-time products states no auto-renew terms.

## Which purchase hook

The StoreKit views run the purchase, so `MidgarStore.purchase(_:)` is not called. `.onInAppPurchaseStart` counts the start (`MidgarStore.noteCheckoutStarted(_:)`), `.inAppPurchaseOptions` supplies the Midgar ID as `appAccountToken` (`MidgarStore.purchaseOptions()`), and `.onInAppPurchaseCompletion` hands the result to `MidgarStore.complete(_:of:)`, which runs the money path of `purchase(_:)`. A completion action also replaces StoreKit's failure alert, so failures arrive as `MidgarPaywallEvent.failed` and the paywall shows its own. `\.purchase` is for custom buttons and cannot be applied to the buttons inside `SubscriptionStoreView`.

visionOS needs no scene-based call: the StoreKit view confirms in its own scene. Use `MidgarStore.purchase(_:confirmIn:)` only for a custom purchase button of your own there.

Restore runs `MidgarStore.restore()`, so restored purchases reach the ledger.

## Review asks

`MidgarReviewPrompter` asks StoreKit for a rating when `MidgarReviewPolicy` (MidgarCommerce) allows it. Make one per app over its policy, call `start()` at launch (it counts the launch and every later return as visits), and report each moment with `note(_:from:)` when its episode ends, passing the view controller it ended on (UIKit) or nothing (SwiftUI, which checks the key window's root). After a two-second beat it checks again that the policy still agrees, the app is in front, that screen is still showing with nothing presented over it and nothing moving, and only then records the ask and calls `AppStore.requestReview(in:)`. A moment that loses its calm is dropped. `cancelPending()` drops an ask still waiting for its beat when the app's own work begins on that screen in a way the prompter cannot see (a press on a hold-to-talk button), and `onAsk` runs after each ask, for an app that keeps its own offers out of a session that asked. Without a screen, the key window is looked for in every scene in front, since an iPad or a Vision Pro can hold several. Apple TV has no rating prompt, so there it only records moments. `MidgarSettingsRow.rate(appStoreID:)` (MidgarUI) is the Settings row that opens the App Store's Write a Review sheet, so anyone can rate whenever they like.

## Tests

- `swift test --filter Paywall` runs the logic tests and renders the plan cards and the footer on macOS (`MIDGAR_SNAPSHOT_DIR` collects the PNGs). On the iOS Simulator: `xcodebuild test -scheme MidgarKit-Package -destination 'platform=iOS Simulator,id=<udid>' -only-testing:MidgarCommerceUITests`.
- The paywall and storefront over the real StoreKit views need StoreKit testing and an app scene, so they run from the StoreKit host (`Tests/StoreKitHost`, see the MidgarCommerce README): `TEST_RUNNER_MIDGAR_SNAPSHOT_DIR=<dir> xcodebuild test -project StoreKitHost.xcodeproj -scheme StoreKitHost -destination <iPhone, iPad or platform=macOS> -only-testing:StoreKitHostTests/PaywallSnapshotTests`. They use `Tests/MidgarCommerceUITests/Paywall.storekit`. The host builds for iOS, macOS, tvOS and visionOS (`-destination 'platform=tvOS Simulator,id=<udid>'`, `'platform=visionOS Simulator,id=<udid>'`), and the plan paywall renders in the layouts of each: an iPhone and a small window, an iPad plus the windows of an unfolded iPhone Duo (951 x 669, 669 x 951, 466 x 678), a Mac sheet and a wide Mac window, a TV (and the focus state) and a visionOS window, in light and dark where the platform has both, plus the scrolled end and an accessibility text size on iOS. Two traps: StoreKit testing reads the prices of `Paywall.storekit` in the Simulator's region, so a Simulator with a comma-decimal region (`en_US@rg=fizzzz`) reports `Product.price` 39 for 39.99; set it with `xcrun simctl spawn <udid> defaults write -g AppleLocale -string en_US` and reboot it. And on macOS StoreKit testing does not grant a purchase to `Transaction.currentEntitlements` (the `MidgarStore` integration tests fail there the same way), so the purchase tests skip their entitlement checks on macOS.
