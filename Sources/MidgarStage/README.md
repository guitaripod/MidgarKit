# MidgarStage

On iPhone, iPad, Apple TV and the Mac: a Metal surface that holds a ProMotion display at 120 while the app builds itself underneath: `MidgarStageView` draws an app's `MidgarStageScene` on a thread of its own from a `CAMetalDisplayLink` asked for one rate and no range (a range settles on 80 as soon as anything animates over the layer), rests at 30 when the scene says nothing moves, and logs its pacing (`<label> in flight: ... fps of ... asked, ... late`). `MidgarStageMacView` hosts any scene on the same loop in an AppKit view from macOS 14; it takes no events, so the view that holds it handles the pointer, and it stops drawing while its window is covered or `isOutOfSight` is set. The hero keeps its own Mac view for now. `MidgarCurtain` raises a stage in a window above the app's and fades it away at the display's full rate; `UIView.fadeAtFullRate` is the fade to use over a stage.

The rules behind it were measured on Solar Beam's opening and Master of Flags' globe (memory `promotion-single-rate-display-link`): the display is uneven for about 0.7 s after an app's first frame, so a scene holds its fast motion until `MidgarStageTick.onTimeRun` shows a steady run; shaders are compiled with the app; `CADisableMinimumFrameDurationOnPhone` must be in the app's Info.plist or a single 120 runs at 60.

A hold-up of a single frame can cost a stage its step with the display for good, and `MidgarStageFooting` brings it back. With glass over the stage the compositor takes two of the display's beats for a picture, and the system then lends the layer a fourth drawable. After a hold-up it takes that one back, and with three the display link hands out two frames every three beats: 80 a second instead of 120. On the iPad Pro M1 (iPadOS 27.4, 2026-12-27) 33 of 34 forced hold-ups of 8 to 80 ms left the stage there for as long as it was watched. The loop now touches a property of the layer that nobody sees, on the main thread, with every late frame until the step is back, and 45 of 45 were back within 0.3 s (`<label> was out of step with the display for N ms` in the log). A pause, a skipped frame, another latency, a new display link or a commit that leaves the layer out do not help.

What a frame draws from is best named from the first frame on (`useResources`): memory the chip first fetches in the middle of a movement is such a hold-up. An 80 MB texture took 6 to 13 ms on the same iPad, and 23 ms once.

A scene that follows something outside the app's own time, such as a song, works its frame out from `MidgarStageTick.shownAt`, the moment the frame will be on screen on the clock `CACurrentMediaTime` reads; `time` is the stage's own.

A stage that leaves its window ends its thread and lets go of its layer, whose three pictures are as large as the screen (33 MB on an iPhone XS, 48 MB on an 11-inch iPad). Until 2027-01-01 the thread stayed for good, and every stage that was ever shown kept those (`MidgarStageLoopTests`). Nothing else gives them back: a surface that is out of sight for long is thrown away and made anew.

Used by Double Kick's opening, Embr, Helia, Solar Beam's stages and the water behind Flaccy's player. Solar Beam's opening predates it and still carries its own copy (`SolarBeamOpening`).

## Ring

`MidgarRingView(label:look:isAmbient:)` (UIKit on iPhone, iPad and Apple TV, AppKit on the Mac) is the ring of light on every page about passing an app on: one strand for its owner and one for each friend who kept the app, at most eight. A light leaves, goes round and comes back, and its return is the next departure, so a lap has no seam (`MidgarRingTests` compares the first picture with the one a lap later). The strands are drawn from a table worked out once per look; `MidgarRingLook.hasRoom` leaves a place for one more.

- `look` may change at any time: a strand that joins grows in. `pulse()` swells once, as when a pass sets out. `turns(under:)` lets a finger turn it, and it runs on when the finger lifts.
- It asks for the display's full rate only while something changes and for 30 a second at rest. `isAmbient` is for a ring beside something else, such as the card in the sidebar: slow, small, never above 30, and one still picture in Low Power Mode.
- Measured on 2026-12-26 by when each picture was shown: 60 a second on the iPhone XS (598 to 600 in every ten seconds for a minute, 8 ms of GPU each) and 120 on the iPad Pro M1 (1,197 to 1,200, under 1 ms).
- `scripts/ring-lap.sh <slug> <RRGGBB> <folder>` films one lap for the web page behind a pass, from the same renderer (`MidgarRingFilmTests` writes the pictures). Run it again when the ring's look changes.
- Under Reduce Motion it draws one picture and holds it. Out of sight (`isOutOfSight`), covered or in the background it draws nothing.
- It says nothing to VoiceOver. Whoever shows it says the same in words beside it.

## Hero

The moving picture at the top of a paywall or an offer, one engine for every app: `MidgarHeroView` (UIKit on iPhone, iPad and Apple TV; AppKit on the Mac from macOS 14) and `MidgarHero` for SwiftUI, which shows one settled picture of the same hero where no stage runs (visionOS, iOS 16, macOS 13). An app tells its hero apart with two things:

- a `MidgarHeroLook`: the light (`glow`, `aurora`, `nebula`, `sun`, `waves`), up to four colours with an optional set for a light surface, what drifts through it (`dust`, `stars`, `embers`, `snow`), how the cards hang (`spotlight`, `fan`, `orbit`, `wall(columns:)`), and whether the light takes its colours from the front card's own picture (`lightFollowsCards`);
- its cards (`MidgarHeroCard`): the buyer's own pictures wherever the app has them (covers, flags, photographs, posters), else a bundled picture or `MidgarHeroCard.symbol`. A hero handed the same ids again keeps the cards it has.

```swift
let hero = MidgarHeroView(look: MidgarHeroLook(palette: [MidgarHeroColor(hex: 0xFF8A3D)], motes: .embers, arrangement: .fan))
hero.show(cards)          // uploaded off the main thread, arrive with an entrance
hero.pulse()              // a plan was chosen
hero.celebrate()          // a purchase went through; keep the screen up for MidgarHeroView.celebrationWorthWatching
hero.energy = level       // 0 to 1, such as the music that plays
hero.onFront = { id in }  // another card took the front of a fanned hand, or set out for it
hero.bring("widgets")     // that card to the front by the shorter way round; hero.advance() for the next one
```

A fanned hand is a tour when each card shows one thing the app sells: the hand moves along by one card every 4.2 seconds through all of its cards (up to twelve, five showing at once), `onFront` names the card in front so a line of text can follow it, and `bring` or `advance` answers a tap; the hand then rests as long as on any card and moves on by itself. Two cards both show, each on its own side. In SwiftUI it is `MidgarHero(front:)`, a binding the hero writes and obeys. A Debug build logs `<label> turns to <id>`.

What it does by itself, so no app has to:

- The surface is clear wherever nothing is drawn and the light reaches past the view by `bleed` and fades out, so the hero has no edge. The view that holds it must not clip.
- On iPhone, iPad and Apple TV the light also rises through whatever lies above the hero, a navigation bar or a close button, and meets the top edge of the screen or sheet (`reachesTop`, on by default): the view measures the strip above it as the page rests, up to `tallestRise` (200 points), and logs `<label> rises N points to the top of its page`. A view in between that clips stops it, and the log says which (`<label> cannot rise: ...`); so does an opaque navigation bar, which hides the light without a word. A Mac hero keeps to its frame.
- It never makes a screen wait for Metal: `MidgarHeroRenderer.prepare()` at launch compiles the pipelines two seconds in, off the main thread, and every hero shares them; the renderer and the cards' textures are made on a queue of their own (`MidgarHeroWorkshop`). Measured on the iPhone XS: made in 0 to 5 ms on the main thread, on screen 38 to 74 ms later.
- It draws on a thread of its own (`MidgarStageLoop`) and asks the display only for what the moment needs (`MidgarHeroDirector`): the fastest rate for an entrance, a pulse, a celebration and a lean, 60 while the cards drift or music plays, 30 at rest. The light is drawn at a third of the pixels and at most 31 times a second, since it is soft everywhere; cards and motes at every pixel.
- The cards lean with the device (`MidgarHeroLean`, one motion manager for every hero) and toward the pointer on a Mac.
- Reduce Motion gives one settled picture that is drawn once and held; Low Power Mode never asks for the fastest rate; a hero that scrolled away (`isOutOfSight`), a covered Mac window and the background draw nothing.
- It logs `<label> made in N ms on the main thread`, `<label> on screen N ms after it was made` and the pacing of every stretch. Launch a Debug build with `MIDGAR_HERO_REHEARSAL=1` and the hero pulses twice, celebrates, hears two seconds of music, moves its hand along twice and brings its first card back by itself (a plan paywall that tours then asks for its last benefit's card, as a tap on that row does), which is how a device run is judged without a hand on the device.

Every frame is `MidgarHeroDirector.frame(look:moment:aspect:)`, a pure function of the look and the moment, so the choreography is unit tested and `MidgarHeroRenderer.snapshot` draws any moment to a picture (`MidgarHeroSnapshotTests`, `MIDGAR_SNAPSHOT_DIR`).

In `MidgarPlanPaywall` it is `MidgarPaywallArtwork.stage`; the paywall pulses it when the plan changes and celebrates on a purchase. Hand-written paywalls host `MidgarHeroView` themselves (Flaccy: `PaywallHeroStage`).
