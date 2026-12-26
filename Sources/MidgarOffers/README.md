# MidgarOffers

Reads the offers Marcus publishes from Libra (`services/offers`), decides on the device which of them this person is shown, and counts how far each one gets. It draws nothing: MidgarCommerceUI, MidgarUI and MidgarPortal do. It imports MidgarCore only, so it builds and tests on Linux.

```swift
let store = MidgarStore(configuration: …, identity: identity, http: http)
MidgarOffers.configure(slug: "flaccy", shop: store)
```

That is all an app writes. The Kit's own screens read `MidgarOffers.shared`: `MidgarPlanPaywall` puts the offered product in the place of the regular one, with the regular price struck through beside it.

An app that was sold before it had a store says what those people have, since no store knows of it. `nil` means it cannot be told yet, and then nothing is offered:

```swift
MidgarOffers.configure(slug: "solar-beam", shop: store) { await PaidEra.verdict().map { $0 ? ["premium"] : [] } }
```

## Who is shown what

`MidgarOffersResolver` is a pure function, and `ResolverTests` tries every kind of person against it. In order:

1. Whoever has the thing for good has it. They never meet a price for it. A subscriber may, but only from a campaign written for subscribers.
2. Not sure counts as paid. Nothing is offered until StoreKit was read, the ledger answered and no purchase waits to be reported, nor when the service has not been heard from for three days, since he may have stopped the campaign meanwhile.
3. A campaign that asks something this version does not know is not shown (`old_version`).
4. The audience: country, tier, platform, language, install date, share of installs, apps owned. Whoever paid for something else in the app counts as someone who never paid, toward the thing on offer: they find its price on the paywall and in the store, so nobody who paid is asked more than a stranger, and they are still never spoken to.
5. The App Store decides whether it is an offer at all: the product has to be on sale here and cost less than the regular one, in the same currency. No price comes from anywhere else.
6. Words in the app's language, else in English, with every blank filled in.
7. The lower `order` gets a place two campaigns want. The store is a shelf, so everything that asked for it is on it (`MidgarOffers.stock`).

The paywall and the store show an offer from the first run on, so nobody pays more than the price on offer. The crown and the ribbon speak first, so they wait until the second run, and they never speak to someone who pays. The ribbon comes out once per run at most, keeps the campaign's pace, and never comes back once it was closed or opened.

## A place of its own

```swift
if let offer = offers.offer(at: .ribbon) { … }
for await _ in offers.changes() { … }   // decide again; take down what no longer `stands`
offers.didShow(offer, at: .ribbon)      // then didOpen or didClose
```

Buying needs no call. `MidgarStore` tells the offers when a product was asked for and bought (`MidgarOffersShopEvent`), whichever screen sold it.

## The Store room

MidgarPortal opens a second room when there is something in it: the passes, the offers that ask for `store`, and owner's prices in my other apps. A card for this app closes the portal and calls `MidgarOffers.openPlans`, which `MidgarOfferRibbon.attach` sets. An app without a ribbon sets it itself:

```swift
MidgarOffers.openPlans = { offer in … }   // show the paywall, with this offer on it
```

`MidgarOffers.pricesElsewhere` says which of my other apps cost this person less, from the ledger's word on what the Midgar ID owns. It is empty until the ledger has answered, and it never carries an amount: the other app shows its own price.

## Products the app was not built with

`MidgarShelf` reads what a product unlocks from its name: `<bundle id>.shelf.<entitlement>.<name>` for the buyer, `<bundle id>.gift.<entitlement>` for a friend. `MidgarStoreConfiguration` accepts only entitlements one of the app's own products unlocks, so no name can invent one.

## Passes and gifts

Whoever owns an app may lend it. A friend opens the link, has everything in the app for a while, and if they buy it within that time or after, the giver picks one of my other apps to keep. `services/offers` decides all of it; the app only asks and shows.

`MidgarOffers.configure` makes `MidgarPasses.shared`, so there is nothing to set up. While passes are switched off for an app (they are until I turn them on in Libra) it asks nothing and shows nothing. The pages are in MidgarPortal behind `MidgarPassDoor`, and an app says only when:

```swift
if MidgarPassDoor.open(url) { return }                   // a link that opened the app
MidgarPassDoor.presentInvitation()                       // in sceneDidBecomeActive: a pass or a gift nobody answered yet
await MidgarPassDoor.presentAfterPurchase()              // once the paywall is gone, after a purchase and not after a restore
cards.append(MidgarPassDoor.sidebarItem())               // the owner's ring; reload on MidgarPasses.didChange
MidgarPassDoor.open(sidebarItem: item.id)
```

- A friend's pass counts as a trial, a picked reward as owned for good (`MidgarStore` reads both from the ledger).
- The friend's name stays on the giver's phone. The giver's name travels in the part of the link after `#`, which no server is sent.
- A problem that is final (`isFinal`: used, taken back, another app's) puts the invitation away; any other leaves it for another try.
- `MIDGAR_PASSES_REHEARSAL=owner|round|none|friend|gifted|subscriber` in a Debug build plays the service, so every page can be seen before passes are on, and `MIDGAR_PASSES_PAGE=passes|bought|send|pick|invitation|gifts|give|store` opens one of them, or the portal's Store room, in an app that calls `MidgarPassDoor.rehearse()`.
- On the Mac the same door opens sheets. `MidgarPassDoor.isOpen` and `row` are for a button in the app's settings, since a Mac sidebar has no foot for the ring.

A gift is the app for good, paid for once by somebody else. It is a campaign whose deal is `gift`, it is sold in the Store room only, and only to people who have the app already. `MidgarGifts.shared` comes with `configure` too, and the same door shows it: the giver's page, the form that takes the payment, and the letter the friend opens. An app that takes part in passes needs nothing more for it.

- The gift is its payment (`gift-<transaction>`), so the link can be sent again until somebody opens it, and money that goes back takes the gift with it. A payment the service has not heard of yet closes the form and says so, and the link follows; nobody is asked to pay twice.
- Before a friend opens one, the phone looks whether they own the app already, which leaves the gift whole, and tells a subscriber that their subscription goes on until they cancel it.
- I can also give one by hand from Libra. Its link stands in a Bug Board answer, where a tap opens it in the app (`MidgarLinkDoor`).

## Drafts

A test install can turn on drafts in the inspector (`showDrafts(_:)`). It then reads `/v1/offers/<app>/test`, which also holds what he has not published. Off by default, never on outside a test install, and nothing about a draft is counted.

## Looking at it before it exists

A Debug build launched with `MIDGAR_OFFERS_REHEARSAL` set to a campaign, as the service serves it, or to `{"campaigns": […], "elsewhere": […]}`, shows that campaign to whoever holds the device. Nothing is remembered or counted, and a product the App Store does not sell yet gets a made-up price of half the regular one, so the crown and the ribbon can be seen in the real app before anything is on sale. The paywall shows only products the App Store knows.

## Through other people's eyes

`MidgarOfferPreview` asks the same rules what a campaign means for someone who never paid, let a subscription end, paid for something else, subscribes, owns it, has it through the family, or is not known yet. `MidgarOffersUI`'s `MidgarOfferStill` draws the ribbon and the crown as pictures, with made-up prices. Libra shows both before anything can be published.

## What is kept

- `<Application Support>/Midgar/offers-<slug>.jws`: the last good document. It is verified again on every read, and the lowest version accepted is kept apart from it.
- `<Application Support>/Midgar/offers-memory-<slug>.json`: when an offer was first seen, how often, and whether its ribbon is done. Forgotten 90 days after the campaign is gone. It never leaves the device.

Tests: `swift test --filter MidgarOffersTests`. `services/offers/test/served.json` is the document both sides are held to, and `services/offers/test/installs.json` what 200 installs count. `OwnerColdStartTests` in MidgarCommerceTests opens an owner's fresh install 200 times on a quick, a slow and a cut network and watches that no price is ever drawn.
