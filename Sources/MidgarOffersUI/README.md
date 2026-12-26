# MidgarOffersUI

Draws the offers `MidgarOffers` decided on: the ribbon on an app's first screen, the campaign's words on the sidebar's crown, and the inspector for test builds. The paywall is `MidgarCommerceUI`'s.

## Ribbon

```swift
MidgarOfferRibbon.attach(to: self) { [weak self] _ in self?.showPaywall(from: "ribbon") }
```

One line in the first screen's `viewDidLoad`, on iPhone, iPad and Mac. The ribbon is part of that screen: a pushed screen, a sheet or a player lies over it, and it goes when the screen goes. It lands when the screen has rested for 1.4 seconds and what a finger would meet there belongs to the screen, stays for 14 seconds unless someone is busy with it, and folds away as the screen scrolls. A screen at the top of its content slides down to make room, so the ribbon never lies on a button or a word of the app's (`MidgarOfferRibbonRoom` borrows the scroll view's top inset and gives it back; a SwiftUI scroll view takes the inset back at once, so a SwiftUI screen passes `makeRoom:` and keeps an empty row of that height at the head of its content, as Double Kick's home does); a screen without a scroll view keeps its layout, so give such a ribbon a place with `below:`. `isGoodMoment` holds it back over a game or a stream, `below:` puts it under a bar of the app's own.

Closing it, by its button or with a swipe up, ends it for the campaign. A ribbon that ran out may come again another day, as the campaign's pace allows.

The light that runs around its edge is two Core Animation animations on the render server. The app does no work per frame.

The ribbon is made ready in steps while the screen rests, with a frame between them, and what has to be looked up for it is looked up off the main thread (`MidgarOfferRibbonView.prepared`). Measured on the iPhone XS on 2026-12-26: 8 of 8 landings without a late frame, where building it in one go held the screen up for 50 to 80 ms. Measure it again with `MIDGAR_DEMO_DEVICE=<udid> scripts/install-demo.sh --no-run` and a launch of the demo with `MIDGAR_OFFERS_REHEARSAL` and `MIDGAR_FRAME_WATCH=1`. Nothing in the landing may start a symbol effect: the first one of a run costs that phone a frame.

## Crown

```swift
func sidebarContent(_ sidebar: MidgarSidebar) -> MidgarSidebarContent {
    outline.content().wearingOffer()
}
```

The tier keeps its name, its cards and what a tap opens. The campaign brings the words, the price, the colour, the light and, if it has any, pictures. Reload the sidebar on each `MidgarOffers.didChange`.

A Mac app whose sidebar has a card of its own asks `MidgarOfferCard` for the offer, its price line and what a press does.

## A paywall of the app's own

`MidgarPlanPaywall` does this by itself. An app that draws its own paywall asks where it loads its plans, and puts the offer in the place of the plan it stands in for, under that plan's own name:

```swift
let offer = MidgarPlanOffer.current(among: plans.map(\.id))
return plans.map { $0.id == offer?.insteadOf ? $0.sold(by: offer!) : $0 }   // buys productID, costs priceDisplay
```

It draws `struckRegular(before:font:color:)` beside the price, `savedBadge()` for its badge and `detail` under it, reads `spokenRegularPrice` to VoiceOver, opens with that plan selected, puts `alreadyHaveIt` on its restore button, calls `didShow()` once the plan is on screen, and loads its plans again on each `MidgarOffers.didChange`. The offers have already checked that the App Store sells the product here for less and that the person does not have it, so `MidgarStore.purchase(_:)` needs nothing more.

One ask a run is enough: the Kit's `MidgarOfferPolicy` and `MidgarReviewPrompter` stay quiet once a ribbon was out, and an ask of the app's own reads `MidgarOffers.hasSpokenUp`.

## Inspector

A long press on the Midgar card in Settings (the context menu on the Mac) lists every campaign on this install and why it shows or does not, turns drafts on, and forgets what was shown. TestFlight and development builds only.

Tests: `swift test --filter MidgarOffersUITests` for the ribbon's moments; `xcodebuild test -scheme MidgarKit-Package -only-testing:MidgarOffersUITests` on a simulator adds the renders.
