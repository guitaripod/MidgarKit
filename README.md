# MidgarKit

The doorway between Midgar apps. One card in a host app's Settings opens the **portal**: a full-screen universe in the spirit of the original watchOS home screen, a honeycomb of solid app icons that you drag around, with a fisheye that keeps the focused app large and everything else orbiting it. Tap an icon to see what it is, tap it again to install it without leaving the app.

- **Every app, everywhere.** The catalog is hosted, so all Midgar apps appear in every host the moment they ship. The host app itself stays in the universe as the "you are here" marker.
- **Knows what you have.** Installed apps get a tick and an OPEN button, the progress ring around the Midgar emblem counts them, and apps that live on another platform say so ("Mac", "iPhone") and offer to send the link.
- **Related apps sit closest.** The ranking puts apps related to the host nearest the centre and apps the person already has further out.
- **Fast by construction.** The portal is drawn with Core Animation layers that only show pictures. A frame sets position, scale, lean, opacity and depth on existing layers, with no paths rebuilt, no layer leaving the tree and no offscreen pass, so the GPU does the work and the display link runs only while something moves. On an iPhone XS a run of drags and taps holds 60 fps with zero to two single-frame hitches in 16 seconds.
- **Private.** Anonymous, aggregate counts only (portal opens, impressions, taps, per placement and storefront). No IDFA, no identifier, no user data. A privacy manifest ships in the package.
- **Native on every Apple platform.** The whole screen is UIKit on iOS, iPadOS, tvOS and visionOS; on macOS an AppKit canvas sits in a SwiftUI screen; SwiftUI wrappers serve SwiftUI hosts.
- **Solid icons.** Every icon is a model of the app's own, rendered by `tools/icons` in the platform repository, and they lean away from the middle as if they lay on a ball. An app that comes to rest in the middle turns around once. The pictures at rest ship in `Resources/icons`; the sheet of a turn (0.5 to 1.1 MB, `PortalTurn`) comes from `midgarcorp.cc/portal` when it is wanted, not in Low Data Mode, and plays in the render server. With Reduce Motion nothing leans or turns. An app without a model shows its App Store icon on a tile.
- **The names on the Home Screen.** The App Store name carries search words and changes with them, so every place that names an app says `called`, the name under its icon. It comes from `[portal] called` in `registry/apps/<slug>.toml`.
- **A Store room.** When this person has passes to give, gifts they gave, an offer that asks for the store, or an owner's price in another app, the portal's header gains a bag. MidgarOffers' README says what is in it.
- **One icon per product.** An app sold as several store records (Flaccy for iPhone and for Mac share a slug) gets one cell: the host's record, else the one made for this platform.

## Install

```swift
.package(url: "https://github.com/guitaripod/MidgarKit", from: "4.4.0")
```

Add `MidgarKit` to every app target that ships. MidgarKit is one package with several products; the `MidgarKit` product re-exports all of them, so `import MidgarKit` and the 3.x entry points (`MidgarEntryView`, `MidgarEntryCard`, `MidgarStoreView`, `Midgar.present`, `MidgarConfig`) keep working. Inside the Midgar monorepo, apps reference `packages/MidgarKit` by path.

## Products

| Product | Holds | May import |
| --- | --- | --- |
| `MidgarKit` | Umbrella: `@_exported import` of every product below | all products |
| `MidgarCore` | Logging, config, HTTP, identity, signals, `MidgarKitVersion` | Foundation, os, Security, DeviceCheck, MetricKit, CryptoKit (Apple only) |
| `MidgarOffers` | The offers Marcus publishes from Libra: reads them, decides on the device whom each is for, counts how far it gets (its README) | MidgarCore |
| `MidgarOffersUI` | Draws them: the ribbon on an app's first screen, the campaign's words on the sidebar's crown, the inspector for test builds (its README) | MidgarOffers, MidgarUI, MidgarStage, UIKit, AppKit, QuartzCore, ImageIO |
| `MidgarCommerce` | StoreKit purchases and entitlements | MidgarCore, MidgarOffers, StoreKit |
| `MidgarCommerceUI` | The shared paywalls: `MidgarPaywall` and the plan picker `MidgarPlanPaywall` (fold-aware, every platform) | MidgarCommerce, MidgarOffers, MidgarOffersUI, MidgarUI, MidgarStage, StoreKit, SwiftUI |
| `MidgarCredits` | AI credit packs on the Midgar ID wallet: balance, history, pack purchase and fast-track credit (replaces `AICredits`) | MidgarCore, MidgarCommerce |
| `MidgarCreditsUI` | The credit store screen for packs on the Midgar ID wallet, under the app's hero when it passes one | MidgarCommerceUI, MidgarCredits, MidgarStage, MidgarUI |
| `MidgarAccount` | Sign in with Apple and account linking | MidgarCore, AuthenticationServices |
| `MidgarUI` | Shared UIKit, AppKit and SwiftUI scaffolding | MidgarCore, UIKit, AppKit, SwiftUI, QuartzCore, CoreText, ImageIO |
| `MidgarPortal` | The portal: catalog, entry card and view, `Midgar.present`, telemetry, resources, privacy manifest | MidgarUI, MidgarCore, MidgarOffers, MidgarOffersUI, StoreKit, UIKit, AppKit, SwiftUI, QuartzCore, CoreText, ImageIO |
| `MidgarIntelligence` | On-device and cloud model access, FoundationModels behind `#if canImport(FoundationModels)` | MidgarCore, FoundationModels |
| `MidgarDemo` | Demo mode and seeded data | MidgarCore |
| `MidgarStage` | Metal stages drawn off the main thread: an opening stage and the hero every paywall shares (`MidgarHeroView`, `MidgarHero`) | MidgarCore, Metal, QuartzCore, CoreMotion, UIKit, AppKit, SwiftUI |
| `MidgarMedia` | Making pictures and clips with AI models, without the screen: model catalogs, the queue, the event stream, the painted region, the portal's choreography (its README) | Foundation |
| `MidgarMediaUI` | The studio that shows it: portal, stage, shelf, options drawn from the catalog, painting (its README) | MidgarMedia, MidgarCore, MidgarUI, UIKit, Metal, simd, QuartzCore, CoreHaptics, CoreImage, ImageIO, UniformTypeIdentifiers |
| `MidgarBoard` | The bug board behind its screens: the report, its outbox and conversation, the facts that go along, on-device reading (its README) | MidgarCore, MidgarIntelligence, FoundationModels, NaturalLanguage, Translation, StoreKit, Network, CoreGraphics, ImageIO, UIKit, AppKit |
| `MidgarBoardUI` | The bug board every app has: `MidgarBugBoard.install(client:)` and a Settings row (its README) | MidgarBoard, MidgarUI, MidgarCore, UIKit, AppKit, SwiftUI, QuartzCore, ImageIO, PhotosUI, QuickLook, UniformTypeIdentifiers |

No product re-exports an Apple framework. A host that only wants the portal can depend on `MidgarPortal` and `import MidgarPortal`. `MidgarAccount` is still a placeholder; Sign in with Apple linking lives on `MidgarIdentity` in MidgarCore. Package traits are not used: FoundationModels is gated with `canImport`, which needs no host configuration.

## Integrate a host app

1. **Put the card first in Settings.** UIKit: `MidgarEntryView().embed(in: cell.contentView, verticalInset: 8)` in a clear, non-selecting cell of height `MidgarEntryView.preferredHeight + 16`. SwiftUI: `MidgarEntryCard()` as a clear list row. macOS: `MidgarEntryView()` or `MidgarEntryCard()`. Tapping the card opens the portal itself; there is no handler to write.
2. **Register the schemes.** The host's own URL scheme is its lowercased bundle id, or its reserved slot when the catalog assigns one (`CFBundleURLTypes`), and `LSApplicationQueriesSchemes` lists exactly what `scripts/midgar_schemes.py` prints: 25 entries, the most iOS 27-linked apps may declare (`QUERY_SCHEME_CAP`), made of the 16 legacy bundle-id schemes and `midgar-01` to `midgar-09`. `--yaml` prints an xcodegen fragment. This is how installed apps are detected and opened; macOS needs nothing. `scripts/sync_schemes.py` brings a host's list under the cap: it keeps the host's other entries (the cap counts them too), then writes the Midgar list cut from the end, so the highest slots go first and a legacy scheme never does. It is a dry run unless given `--write`. The portal checks an app's `slot`, its `scheme` and its legacy bundle-id scheme and counts it installed if any answers.
3. **Let it run at 120 Hz.** On iPhone set `CADisableMinimumFrameDurationOnPhone` to `YES` in the Info.plist; without it iOS holds the whole app to 60 Hz on a ProMotion iPhone, and the portal says so once in the host's log. An iPad needs nothing. The portal asks for the display's fastest rate only while it moves and 30 Hz for its ambient motion (the bob, the twinkle, the pulse), so an idle portal refreshes 24 to 30 times a second instead of 48 (iPhone Air) or 120 (iPad Pro). The host's own animations, display links and Metal views name their rate the same way, through `MidgarFrameRate` in MidgarCore: `spring.preferredFrameRateRange = MidgarFrameRate.motion.range()`.
4. **Ship it.** `scripts/audit_hosts.py --app Some.app --bundle-id com.example.app` checks a built app, and without arguments checks every host in `scripts/hosts.json`.

To open the portal from your own button: `Midgar.present(from: viewController, config: MidgarConfig(placement: "profile"), sourceView: button)`. The iris grows out of `sourceView`.

## Adding an app

1. **Publish it.** The worker reads the developer's App Store page every six hours and adds any live app it does not know, with its name, subtitle, icon and platform. It shows up in every host on the next catalog refresh. No host app changes and no release.
2. **Curate it (optional).** Add an entry to `worker/catalog.meta.json` for a better tagline, accent colour, topics, related apps, `featured` and `value`, then `python3 -I worker/scripts/gen_catalog.py` and `wrangler deploy`.
3. **Give it a solid icon.** Model it in `tools/icons` (its README, A new app). Until then the portal shows the App Store icon on a tile.
4. **Make it read as installed (optional).** Give the entry a reserved `scheme` such as `"midgar-07"` and register that scheme in the new app's own `CFBundleURLTypes`. `scheme` is only for apps whose sole scheme is a slot: releases 3.0 and 3.1 query nothing else for an app that has one. Hosts may declare at most 25 `LSApplicationQueriesSchemes` entries, so the slots are a budget, not a free reserve: `audit_hosts.py` fails any host above 25.

Migration path: today each of the 16 apps has a `slot` in `worker/catalog.meta.json` (`midgar-01` to `midgar-16`, a separate key so older hosts keep querying the bundle-id scheme) but still answers on its bundle-id scheme. Each app registers its own slot in `CFBundleURLTypes` at its next release. Hosts list the 16 legacy schemes plus `midgar-01` to `midgar-09` until every app has shipped that; after that, hosts list `midgar-01` to `midgar-25` only and the legacy schemes drop out.

## Identity (MidgarCore)

`MidgarIdentity` is the client of the Midgar ID (D12). Create one per app and let it authorize the app's HTTP client:

```swift
let http = MidgarHTTPConfiguration(appID: "solar-beam")
let identity = MidgarIdentity(httpConfiguration: http, bundleID: "com.midgarcorp.solarbeam")
let client = MidgarHTTPClient(configuration: identity.authorizing(http))
let appAccountToken = UUID(uuidString: try await identity.midgarId)
```

`appID` is the registry slug. The first call anywhere mints the ID (App Attest where supported, unverified otherwise), later apps and devices attach to it through the synchronizable keychain item, and refresh tokens are signed with an App Attest assertion. Add `registry/generated/identity.entitlements` (written by `midgar gen`) to the app's entitlements.

- **Wrong credential.** When `/attach` answers `identity_not_found` or `credential_expired`, the shared item is dead and a new identity replaces it. `invalid_credential` means another device rotated the credential and keychain sync is behind: the shared item stays, the call throws the transient `MidgarIdentityError.credentialPendingSync`, and the attach is retried on a later call, at most once an hour (earlier if sync delivers a different credential). The first failure time lives in the per-app item; only seven days of continuous `invalid_credential` mint a new identity, with a warning in the log.
- **App Attest needs no entitlement.** App Store and TestFlight builds attest in Apple's production environment whatever the `com.apple.developer.devicecheck.appattest-environment` entitlement says, and a development build without it attests in the sandbox, which identity accepts as the `development` tier, so no App ID capability or profile change is involved. An app that must not create an App Attest key (Master of Flags, a Kids Category app) passes `attestation: MidgarUnsupportedAttestation()`, and its IDs stay on the `unverified` tier.
- **App Attest that does not work** (4.3.1). Where `isSupported` is true but key generation or attestation still fails on the device (an App ID the identity registry does not know, a Mac or an extension where App Attest does not run), or the service answers `attestation_invalid`. The mint or attach then runs again without evidence, so the app still gets a Midgar ID on the `unverified` tier (no free grants; purchases work). The failure is remembered in memory until the process ends, so refreshes and attaches do not generate a key each time, and the next launch tries again. Apple's attestation service being unreachable (`MidgarAttestationError.unavailable`) still throws, because a keyless session stays keyless. Proofs for a key-bound session need an assertion and have no fallback.
- **A build the registry does not know.** `unknown_bundle_id`, `app_mismatch` and `unknown_app_id` are the service's last word for this run: every later call throws the same error without a request, and the next launch asks again. A test copy under a bundle ID of its own therefore runs without an identity and costs one request a launch, not one for each call. An outage or being offline is still tried again.
- **Linking Sign in with Apple** takes two steps, because the identity token must carry the nonce of a server challenge. `prepareAppleLink()` returns a `MidgarAppleLinkRequest`; put its `nonce` into `ASAuthorizationAppleIDRequest.nonce`, run the sheet, then call `linkApple(identityToken:with:)`. The link is proved with an App Attest assertion for a key-bound session and with the ID credential otherwise. The challenge is spent by the attempt, so a failed link needs a new `prepareAppleLink()`.
- **`deleteIdentity()`** proves itself the same way and is sent exactly once. When the answer is lost, a later call that finds the identity gone counts the deletion as done and clears both keychain items.
- **Tokens.** `identity.authorizing(configuration)` wires the identity in as the token provider and invalidator. A request the service rejects with `token_expired` or `invalid_token` is sent again once with a fresh token; a provider that cannot produce a token fails the request with `MidgarHTTPError.tokenUnavailable(isTransient:)` instead of sending it without `Authorization`. Call `invalidateAccessToken()` yourself when a service outside `MidgarHTTPClient` rejects the token. Expiry is counted from the reply's `expiresIn` on the device clock, so a skewed clock cannot cause a refresh on every call. The token is kept with the session in the app's own keychain item and the next launch uses it for the rest of its hour, unless the clock was set back; once a token was rejected in a run, that run asks for a new one.
- **`midgarId`** is the ID the service last returned to this app's session, and it follows the service after a merge or a recovery. It is not the shared item's ID: after a merge on another device the shared item still names the merged-away ID for up to seven days.
- **Keychain entitlement.** Without the keychain access group entitlement (`errSecMissingEntitlement`, -34018) the identity falls back to an app-local item for that run and logs one warning; such an app has an identity of its own until the entitlement is added. App extensions pass their host app's bundle id as `bundleID`, because the service checks it against the host app's registry entry and App Attest binds to it.

`deleteIdentity()` and `export()` cover erasure and the data export.

`midgarTokenHeader(within:)` (4.3.0) answers the `X-Midgar-Token` header with the current access token, or nil when the identity does not answer within the timeout. It never throws and never waits longer than the timeout, so a call that carries the header is never held up by it. `AsyncTimeout.run(for:operation:)` is the public primitive behind it. Handing mako the Midgar ID on every AICredits call is one line:

```swift
let credits = AICreditsConfig(
    baseURL: backendURL,
    appID: "myapp",
    additionalHeaders: { await identity.midgarTokenHeader(within: .seconds(2)).map { [$0.name: $0.value] } ?? [:] }
)
```

## Errors and public enums

`MidgarHTTPError` keeps the envelope's `code` for 401, 402, 404 and 429 (`.unauthorized(code:)`, `.paymentRequired(code:)`, `.notFound(code:)`, `.rateLimited(retryAfter:code:)`); `serverCode` reads it for every case that has one, and a pattern without the payload (`case .unauthorized:`) ignores it.

MidgarKit adds cases to its public enums in minor releases (`MidgarHTTPError`, `MidgarIdentityError`, `MidgarIntelligenceError`, `MidgarConfigError`, `MidgarAttestationError`, `MidgarKeychainSlot`, the demo and routing enums). Clients must switch over them with `@unknown default`:

```swift
switch error {
case .offline, .timeout:
    retryLater()
@unknown default:
    show(error.localizedDescription)
}
```

## Demo mode

MidgarDemo enters demo mode only in DEBUG builds, or in a release build whose Info.plist sets `MidgarDemoEnabled` to `YES`. Any other build ignores the launch contract. Details in `Sources/MidgarDemo/README.md`.

## Config

`MidgarConfigStore` verifies every document against the pinned keys, rejects a document whose `minVersion` or `kill` has the wrong type, and keeps the highest accepted version in a `UserDefaults` suite (`cc.midgarcorp.midgarkit.config`) apart from the cache file, so deleting or swapping the cache cannot roll the app back. On Linux verification still fails closed, because it needs CryptoKit; follow-up: add swift-crypto so Linux clients can verify.

## Model features by region

Midgar's servers answer HTTP 451 `unavailable_in_region` on every model route (mako's chat, image and realtime routes, flaccy-api's model routes, the facts worker) in the countries the model providers do not serve, China mainland and Hong Kong among them (`services/lib/src/region.ts`). An app with model features hides them, and the paywall lines that sell them, while `MidgarModelRegion.shared.modelsAvailable` is false:

```swift
await MidgarModelRegion.shared.refresh(client: client)          // at launch and on returning to the foreground; GET /v1/region
MidgarModelRegion.shared.note(statusCode: http.statusCode)     // after a model call made outside MidgarHTTPClient
MidgarModelRegion.shared.note(error)                           // after a MidgarHTTPClient model call fails
```

The answer starts true, follows the device when it travels and is kept in the standard user defaults; `didChangeNotification` posts when it flips. A refused call through `MidgarHTTPClient` arrives as `MidgarHTTPError.server(status: 451, ...)`, whose description is `MidgarModelRegion.unavailableMessage` ("Not available in your region.", in the 26 languages the apps ship), the line to show where the feature was. It names no country, provider or law.

Generative features that run on the device (Apple Foundation Models, MLX models) need no server, so the 451 never reaches them; they check `MidgarModelRegion.shared.onDeviceGenerationAvailable` instead, which `refresh(client:)` sets to false for a China mainland App Store account (`Storefront.countryCode == "CHN"`). Hiding them there lets an app keep its China listing and answer No on Apple's China AI declarations.

## Signals

`MidgarSignals` (in MidgarCore) is the anonymous analytics client (D7): no vendor SDK, no Midgar ID, no device id, no `Authorization` header. It queues named events with a few props and sends them in batches to `POST /v1/signals/events`; the server (`services/signals`) keeps daily counts per app, event and platform.

```swift
MidgarSignals.configure(
    configuration: MidgarHTTPConfiguration(appID: "dream-eater"),
    config: { configStore.current }
)
await MidgarSignals.shared?.send(.funnelStep(step: .demoOpened))
```

- `send(_:)` takes a generated `MidgarSignal` (from `registry/signals.yaml`, so names, props and values are closed sets) and enforces on the device how often one install may send it. `each` always goes. `daily`, `weekly` and `monthly` go once per UTC day, ISO week or month per distinct combination of props (UTC on every device, because the server dates an event by the UTC day it arrives), `lifetime` once per install per combination, and `per-period` (`app.active`) once per period named by its `period` prop. The uniqueness ledger is one small file, `signals-ledger-<app>.json`, kept in memory and written at most every 5 seconds and on `flush()`, with the entries of passed periods dropped on each write. `send` does no disk or network work. `record(_:props:)` stays for raw names and skips the uniqueness.
- Events whose registry entry says `cohort: true` carry a `cohort` prop: the install's ISO week (`YYYY-Www`), taken from the creation date of the app's own container (the home directory on iOS, tvOS, visionOS and a sandboxed Mac app, which the system creates at install and keeps across updates; `<Application Support>/<bundle id>` for a Mac app outside the sandbox), so installs that predate Lifestream get their real install week and no app has to say anything. A date in the future is clamped to now, a date before 2020 is `legacy`, and a date that cannot be read falls back to the week of the first launch. The week is decided once and kept in `signals-cohort-<app>.json`.
- `MidgarSignals.isEnabled` (on by default, kept per app) turns sending off, empties the queue and deletes the ledger and the crash reports that wait. Midgar apps leave it on and show no switch: the counts carry no identifier (D7).
- Only an App Store copy of the app sends: before its first request, and before a crash card is queued, `MidgarSignals` asks `MidgarSignalsInstallSource` where the run came from. A simulator, a `DEBUG` build, a bundle with no App Store receipt and an install StoreKit places off production (`AppTransaction.environment`) empty the queue and stop recording; a receipt StoreKit cannot place just now is still counted.

- Props are `String`, `Int`, `Double` or `Bool` (`MidgarSignalValue` takes literals). Strings are cut to 64 characters. Only names and props from the server schema are kept; the server drops an event with an unknown name or prop and counts it.
- Events go out 10 seconds after the first of a run and then every 60 seconds while any wait, when 20 are queued, and the moment the app leaves the foreground, in batches of at most 50 events and 32 KB; the automatic ones are at least 10 seconds apart. The queue holds 500 events (oldest dropped first) and is saved to `Application Support/Midgar/signals-<app>.json` within 5 seconds of a change and whenever a batch leaves or `flush()` runs, so unsent events survive a relaunch. An Apple TV app may not write to that folder, so there MidgarKit keeps this file and all its other state (the usage counts choice, the ledger, the purchase, offer, review and config caches) in `UserDefaults` under the same path, and in the caches what is larger than 32 KB.
- Each batch gets a random number before it leaves and keeps it until the server answers, across launches too. The server counts a number once, so a batch whose answer got lost is sent again and still counted once. The number is on disk before the batch leaves; while the disk refuses it nothing is sent. Events that were never sent go first and only then the batch that has waited longest for an answer, so on a network that swallows every answer nothing new waits behind it. A request that had no connection to go over is taken back, and its events leave with the ones that came since.
- Offline, a timeout and 5xx keep the events, and each failure in a row doubles the wait before the next automatic request, from a minute to an hour. 429 keeps them and waits for `Retry-After` (60 seconds without one). Any other 4xx drops the batch and logs once.
- Leaving the foreground sends everything queued by itself, under `ProcessInfo.performExpiringActivity`, so the system lets the request finish: a visit of a few seconds is counted that day, not at the next launch or never. There is nothing to call. `await MidgarSignals.shared?.flush()` does the same by hand; it ignores the spacing and the waits after a failure, but waits out a `Retry-After`.
- A `daily`, `weekly`, `monthly` or `per-period` event that is still queued when its period ends is moved into the current period, or dropped when the current one already has its own, so an event sent late is counted once. One that left without an answer is dropped with its period, because the server may have counted it in it.
- The `signals` key in the app's remote config `kill` list turns `send` and `record` into no-ops and empties the queue. Pass `config: { store.current }` so the client reads it.
- `X-Platform` comes from the OS (`ios`, `ipados`, `macos`, `tvos`, `visionos`, `watchos`, `android`, `linux`) and `X-App-Version` from `CFBundleShortVersionString`.
- `MidgarSignals.configure` reports the install active: one `app.active` event per UTC day, ISO week and month (`period` `day`, `week`, `month`, through the generic `send` path), each time the app comes to the front, so summing a period's daily counts gives the distinct active installs with no identifier sent. A launch the system makes in the background, for a location, a refresh or a push, is not a visit and counts nobody. Nothing to call, but call `configure` before the app is in front (`didFinishLaunching` or the `App`'s `init`).
- iOS and macOS: `await MidgarSignals.shared?.startCollectingMetrics()` subscribes to MetricKit. Each daily metrics payload becomes one `metrics.daily` event (`coldLaunchMs`, `hangSecondsPerHour`, `foregroundSeconds`, `peakMemoryMB`) and each diagnostic payload one `metrics.diagnostics` event (`crashes`, `hangs`, `diskWrites`, `cpuExceptions`).
- Crash replies: call `MidgarCrashReplyBanner.install()` (MidgarUI, nonisolated) before `MidgarSignals.configure`. The device remembers the fingerprints the server gave its crash and freeze cards (at most 8, for 90 days) with the version that crashed, which the card says itself, and at launch or on return to the foreground shows one banner in the developer's voice: the report arrived, then "Fixed in this version" or, once the fixing version is live on the App Store, Update. While a report is open it asks `GET /v1/signals/diagnostics/status` and Apple's lookup at most once a UTC day each; with nothing open it does no work. A host with its own surface sets `MidgarCrashReplyPresenter.current` instead. The fix is recorded with `midgar crashes fix ID VERSION`.
- Purchases count themselves: `MidgarStore` sends `paywall.checkout` when a checkout starts and by how it ended, and `paywall.purchase`, and MidgarKit's own purchase screens send `paywall.view` once per presentation with the `placement` they are given. An app with a purchase screen of its own calls `MidgarPaywallMoments.noteShown(placement:)`, and no app sends the other two.
- The portal reports `portal_open`, `impression`, `tap`, `loaded` and `launch` through `MidgarSignals.shared` with the props `appId`, `storefront` and `placement` (an app's own placement that the registry does not list, such as `create`, is sent as `feature`). It sends nothing, and keeps working, until the host calls `MidgarSignals.configure`. The host app is identified by the client's `X-App-ID`, so a host must configure signals with its registry slug.

## Usage Counts screen

`MidgarUsageCounts` (MidgarUI; `MidgarUsageCountsViewController` for UIKit and AppKit hosts) is an optional Settings screen: the switch with what usage counts are and what turning them off does under it, every event the app may send with its purpose, grouped by how often it is sent and read from the generated `MidgarSignalCatalog`, what a crash report holds and the day the last one left, the app's latest weekly numbers from `https://api.midgarcorp.cc/v1/ops/public/stats` (one uncredentialed `GET`, no retry), and a link to https://midgarcorp.cc/open, unless the app passes `linksOut: false` (Master of Flags, a Kids Category app, where nothing may leave the app without a parental gate). `MidgarSettingsRow.usageCountsDetail(perform:)` opens it. A new or reworded purpose in `registry/signals.yaml` needs its translations in MidgarUI's string catalog; `UsageCountsStringsTests` fails until they exist.

Tests: `swift test --filter Signals`. `MIDGAR_LIVE_SIGNALS=1 swift test --filter SignalsLive` sends one real `app.launch` for `dream-eater` to production, which leaves a row in `daily` that must be deleted afterwards.

## Logging

Logs go to `Library/Logs/app.log` with rotation (`Library/Caches/Logs/app.log` on tvOS, where apps can only write to their caches). A log file that is deleted while the app runs is created again on the next write, and the `Library/Logs` directory is excluded from iCloud and device backups.

### Frame watch

`MidgarTabMap` and `MidgarTabs` (MidgarUI, iOS 18 and later) make an app's tab bar, its iPad and Mac sidebar and the rows of its phone sidebar from one list of places, so a tab moves by changing one line ([its README](Sources/MidgarUI/Tabs/README.md)).

`MidgarPromptBox` (MidgarUI, iOS 17 and later) is the box somebody writes a wish or a message in: glass, an optional plus, the words and one round button. It comes from Tailscode's message box, without the chat around it. One line is a capsule; from the second line the words take the whole width over a row of the buttons, up to `mostLines`, after which they scroll and fade at the edge. Its words live in a text view that always scrolls, because one that does not asks the layout for all of them on one line and pushes the box off both sides of the screen. The app passes its colours (`MidgarPromptBoxStyle`), its font, what the button does with and without words (`MidgarPromptFace`, whose `held` names what holding it does) and every word on it; `isOneParagraph` makes Return press the button and joins pasted lines, `most` cuts what is too long. Pin its foot to the keyboard's layout guide and its top at or under the safe area's: its height gives way when there is no room. Libra's Kaiku uses it. What belongs to one app stays there: chips, mentions, dictation, pictures and power are Tailscode's.

`MidgarFrameWatch` (MidgarUI) says in the app's log how long the main thread kept the display waiting, for a debug run on a real device nobody is tapping and Instruments is not attached to. Every wait of 50 ms or more is a line as it happens (`Frame wait 76 ms`), and `report("until the sheet")` adds the stretch since the last report (`Frame watch, until the sheet: 412 frames, worst wait 76 ms, 3 late, 1 of 50 ms or more`; late means at least one frame was dropped). An app starts it from its own debug launch switches, or calls `MidgarFrameWatch.shared.startIfRequested()` at launch inside `#if DEBUG`, after which `MIDGAR_FRAME_WATCH=<seconds>` in the launch environment reports at that pace: `xcrun devicectl device process launch -e '{"MIDGAR_FRAME_WATCH":"2"}' <bundle id>`, then pull `Library/Logs`. `MidgarFrameTally` holds the arithmetic and its tests.

### Film pace

`MidgarFilmPace` (MidgarCore) runs a debug build slower than life for a recording: `MIDGAR_FILM_SLOW=4` in the launch environment makes `MidgarFilmPace.factor` 4, and a release build is always at 1. A take of the slowed app played back that many times faster has a frame of its own for every frame of the video, so nothing the simulator or the recorder missed is seen. `MidgarFilmPace.slowWindows()` (MidgarUI, call it at launch) slows everything Core Animation times in every window, `.midgarFilmPace()` on the root view slows what SwiftUI animates with `withAnimation`, delays included (an `.animation(_:value:)` below it sets its own animation and keeps life speed), and an app's own clocks and waits go through `appTime(_:)` and `stretched(_:)`. A layer drawn from a display link must keep life speed inside a slowed window (give it the inverse speed), or its link ticks that many times less often. The recording steps are in `ops/runbooks/screenshots-and-previews.md`.

## Configuration

```swift
MidgarConfig(
    endpoint: MidgarConfig.defaultEndpoint, // catalog service
    excludedBundleIDs: [],                  // apps to leave out of the portal
    enableTelemetry: true,                  // anonymous counts, sent through MidgarSignals
    storefront: nil,                        // nil uses the device region
    placement: "settings",                  // reported with every event and the App Store campaign token
    providerToken: MidgarConfig.defaultProviderToken
)
```

Product pages open with a campaign token `<host>-<placement>` and the provider token, so App Store Connect can credit installs to the host and placement that drove them. Only people who share analytics with developers are counted, so treat the numbers as a lower bound.

## The catalog service

[`worker/`](worker/) is a Cloudflare Worker with a D1 database.

| Route | Purpose |
| --- | --- |
| `GET /v1/catalog` | The curated catalog (from `catalog.json`, overridable through the `catalog` KV key) plus auto-discovered apps, each rated app with the worldwide `rating` and `ratingCount` its page on midgarcorp.cc shows (read from the site's `/ratings.json`, kept in the `ratings` KV key, at most half an hour behind) |
| `GET /v1/discovered` | The apps the scheduled lookup found, as stored in the `discovered` KV key |
| `POST /v1/event` | Anonymous counters: `portal_open`, `impression`, `tap`, `loaded`, `launch`, by host, storefront, placement and day |
| `GET /v1/stats?by=app\|source\|storefront\|placement\|day&since=YYYY-MM-DD` | Aggregates; send the stats key as `Authorization: Bearer <key>` |

Apps live on the App Store appear in every host automatically: a scheduled run every 6 hours looks up the developer's apps and adds any that the curated catalog lacks, with sensible defaults (`auto: true`; inspect them at `GET /v1/discovered`). `catalog.meta.json` is only needed to improve them (tagline, accent, topics, related, platforms, value, featured/order) or to add `hide` (an array of bundle ids kept out of the portal) or `staged` entries; curated entries always win.

Edit `worker/catalog.meta.json` (taglines, accents, topics, related apps, platforms, value), then `python3 -I worker/scripts/gen_catalog.py` merges it with live App Store data, rewrites `catalog.json`, the bundled fallback and the icons in `Resources/icons`. `worker/scripts/audit_catalog.py` fails when a live app is missing from the catalog. Deploy with `wrangler deploy` from `worker/`.

## Developing

- `swift test` runs the portal engine tests (lattice, lens, camera physics, ranking, controller) in `MidgarPortalTests` and a module test per product.
- `MIDGAR_SNAPSHOT_DIR=/tmp/shots swift test --filter MidgarPortalTests.PortalSnapshotTests` renders the portal and the entry card to PNGs on the Mac (`MIDGAR_SNAPSHOT_SIZE=393x852`, `MIDGAR_SNAPSHOT_PLATFORM=mac`, `MIDGAR_SNAPSHOT_HOST=<bundle id>`).
- On an iOS or tvOS simulator, `xcodebuild test -scheme MidgarKit-Package -only-testing:MidgarPortalTests` adds `PortalLayoutSnapshotTests` (phone both ways, iPad, television: the card never covers a near icon) and the "Your Midgar" renders; `TEST_RUNNER_MIDGAR_SNAPSHOT_DIR` saves the PNGs. They show the portal's icons without their size and lean, which a snapshot cannot draw: look at those in the demo (`MIDGAR_SELFTEST=1`).
- `scripts/install-demo.sh` builds `Examples/MidgarDemo`, installs it on the iPhone Air, runs a scripted self test (frame pacing and screenshots, Debug builds only) and collects the report. Launched with `MIDGAR_SELFTEST=perf` the self test takes no screenshots, which stall the main thread and the render server, so an `xctrace` Animation Hitches recording over it shows only the portal's own frames.
- `scripts/check_strings.py` validates the string catalog.

## Requirements

iOS 16, macOS 13, tvOS 16, visionOS 1, Swift 6.0 (the package builds in Swift 6 language mode). Liquid Glass is used on iOS, macOS and tvOS 26 and later.
