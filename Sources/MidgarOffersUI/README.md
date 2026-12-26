# MidgarOffersUI

Draws the offers `MidgarOffers` decided on: the ribbon on an app's first screen, the campaign's words on the sidebar's crown, and the inspector for test builds. The paywall is `MidgarCommerceUI`'s.

## Ribbon

```swift
MidgarOfferRibbon.attach(to: self) { [weak self] _ in self?.showPaywall(from: "ribbon") }
```

One line in the first screen's `viewDidLoad`, on iPhone, iPad and Mac. The ribbon is part of that screen: a pushed screen, a sheet or a player lies over it, and it goes when the screen goes. It lands when the screen has rested for 1.4 seconds and what a finger would meet there belongs to the screen, stays for 14 seconds unless someone is busy with it, and folds away as the screen scrolls. `isGoodMoment` holds it back over a game or a stream, `below:` puts it under a bar of the app's own.

Closing it, by its button or with a swipe up, ends it for the campaign. A ribbon that ran out may come again another day, as the campaign's pace allows.

The light that runs around its edge is two Core Animation animations on the render server. The app does no work per frame.

## Crown

```swift
func sidebarContent(_ sidebar: MidgarSidebar) -> MidgarSidebarContent {
    outline.content().wearingOffer()
}
```

The tier keeps its name, its cards and what a tap opens. The campaign brings the words, the price, the colour, the light and, if it has any, pictures. Reload the sidebar on each `MidgarOffers.didChange`.

A Mac app whose sidebar has a card of its own asks `MidgarOfferCard` for the offer, its price line and what a press does.

## A paywall of the app's own

`MidgarPlanPaywall` does this by itself. An app that draws its own paywall reads `MidgarPlanOffer(MidgarOffers.shared?.offer(at: .paywall), among: planIDs)`: it puts `productID` in the place of `insteadOf` under the plan's own name, `regularDisplay` struck through beside `priceDisplay`, `savedBadge()` for its badge, `spokenRegularPrice` in the label VoiceOver reads and `alreadyHaveIt` on its restore button, and says `didShow(_:at: .paywall)` once the plan is on screen. The offers have already checked that the App Store sells the product here for less, so a paywall that buys by product id needs nothing more (Embr's `StudioProStore.plan(_:)`); one that buys through a `StoreProduct` loads it first (Flaccy's `PlanCampaign`).

One ask a run is enough: an app's own sheet with an offer or its request for a rating waits while `MidgarOffers.shared?.hasSpokenUp` is true.

## Inspector

A long press on the Midgar card in Settings (the context menu on the Mac) lists every campaign on this install and why it shows or does not, turns drafts on, and forgets what was shown. TestFlight and development builds only.

Tests: `swift test --filter MidgarOffersUITests` for the ribbon's moments; `xcodebuild test -scheme MidgarKit-Package -only-testing:MidgarOffersUITests` on a simulator adds the renders.
