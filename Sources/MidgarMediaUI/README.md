# MidgarMediaUI

The studio every Midgar app makes AI pictures in, on iPhone and iPad (UIKit and Metal, iOS 16 and later; empty elsewhere). It takes its colours and letters from the app's `MidgarTheme`, or from a `MediaStageLook` the app hands it, and its 61 strings come in 26 languages.

| Part | Is |
| --- | --- |
| `MediaStudioView` | A whole screen: the stage, the shelf and the app's own row of actions, placed in what the app's bars leave (`covered`). A low window moves the shelf to the side; nothing goes under a sidebar |
| `MediaStageView` | The stage alone. It is handed a `MediaStageState` and gets from the last one to that one by itself: the photo goes in, sketches form inside the opening, the picture breaks through |
| `MediaPortalView` | The opening alone, a Metal layer on a thread of its own |
| `MediaShelfView` | The strip of what is coming and what was made |
| `MediaOptionsViewController` | The controls of a model, drawn from its catalog: what matters first, the rest after it. Where one answer of a choice costs more than another, every chip says what the whole order costs with it. `inSheet(from:)` presents it |
| `MediaRegionViewController` | Painting over the part of a photo that may change, with a finger, a Pencil or nine switches |
| `MediaRecipe.summary(in:hasReference:)` | The changed settings in one short line, for a composer |

```swift
let studio = MediaStudioView(look: MediaStageLook(), furniture: MediaStageColumn())
studio.shelf.onPick = { id in }
studio.actions = saveAndShareRow
studio.covered = UIEdgeInsets(top: bar.maxY, left: safe.left, bottom: composerHeight, right: safe.right)
studio.show(state, shelf: items, picked: id)
```

`MediaStageState(job:sketch:others:note:)` turns a job of `MediaQueue` into a state. `MediaStageFurniture` is what stands on an empty or a failed stage; `MediaStageColumn` is the plain one, and an app may bring its own. PixiePocket (`Features/Generation/Studio`) is the reference host.

## What it takes care of

- **Speed.** The opening is drawn off the main thread at the display's own rate and slower when nothing moves; it draws nothing while it is covered, out of sight or in the background. Pictures are uploaded off the main thread. Measured on 2026-12-27 over two pictures in a row in PixiePocket: 60 a second on the iPhone XS with no wait over 47 ms, 120 on the iPad Pro M1 with none over 25 ms. What an app does the moment a picture lands is in that frame too: PixiePocket counts for its rating prompt a second and a half later. Call `MediaStageView.prewarm()` once a screen is up, so the first opening does not wait for its shaders.
- **Long work.** A film takes half an hour, not seconds: with `MediaStageState.isLong` the opening is drawn 60 times a second and faster only for a moment when something happens, and its sketch, a picture of the work, stays plain to see. Libra's Kaiku follows a film being made that way, on a stage in a scrolling list, and sets `isCovered` while it is scrolled away. On a card it stands in a transform half as large, with `shrink` at 2, so a quarter of the pixels are drawn.
- **iOS 16** has no `CAMetalDisplayLink`; there, and without Metal, `MediaPulseView` stands in.
- **VoiceOver.** The stage is one element that says what is happening and what it shows; a picture made from a photo has Show Original as an action, tiles say their words and state and offer Stop, and the region can be set by nine switches instead of a finger. The demo's `MediaStudioTests` runs Apple's audit over all of it.
- **Reduce Motion** draws the opening still and fades where it would fly. **Dynamic Type** reaches every label up to the largest size. **Haptics** follow `MidgarHaptics.shared.isEnabled` and are never the only sign of anything.
- **Holding** a picture shows what it was made from (`before`). A tile can be dragged to another app when `shelf.drag` answers.

## Keep, when the opening is changed

- Ink that is carried in from outside the field is thrown away, or colour at the screen's edge is drawn out into a band across it.
- Light on a dark ground keeps its hue (`shone` in the shaders): film applied to each channel turns every strong light white.
- The display link runs at the display's own rate and only the frames that are due are drawn (`MediaPace.isDue`). A link that asks a 120 Hz iPad Pro M1 for 60 got 220 of 300 frames whenever nothing else kept the display busy.
- The opening lowers its own resolution where a frame takes the GPU over 66 % of its time (`MediaPortalView.affordable`), which took an iPhone XS from 14.7 ms to 9 ms at 60 a second. An iPad Pro M1 draws a whole render at 120 in 4.5 ms.

The demo app (`Examples/MidgarDemo`, launched with `MIDGAR_DEMO_SHELL=media`) runs all of it without a server.

The opening can be looked at without a device: `swift run --package-path Examples/portal-render portal-render sheet out.png --picture some.png` on a Mac draws a whole render as a row of moments (`tempers` shows how renders differ, `film` writes every frame and `bench` says what one costs the GPU).
