# Sidebar

The iPad's sidebar on an iPhone, one engine for every app (iOS 17 and later): a panel of glass that a swipe to the right pulls over the first screen of the app's stack, from the left edge or from anywhere there that has nothing of its own to scroll that way, and that a bar button opens too. A screen further in keeps the swipe for going back. Ported from Crucible's home sidebar, which it replaces (P6.82, brief `roadmap/proposals/midgar-sidebar-2026-12-07.md`).

Each app decides what its sidebar lists, because the point is that app's iPad sidebar on its iPhone: where the iPad has a sidebar, the iPhone lists at least its places, from one outline both read, with a test that the two id lists match. How the sidebar looks is decided here once, in `MidgarSidebarStyle`, from the app's `MidgarTheme.current`: a change there reaches every app. An app's only say is its theme: it calls `MidgarTheme.install(MidgarTheme(accent: MidgarColor(tint)))` where it sets up its own look (`MidgarColor(_:)` takes a dynamic `UIColor`'s light and dark values), and `MidgarTheme.didChange`, posted only when the theme really changes, makes a built panel draw itself again in the new accent.

## What it lists

`MidgarSidebarContent` is plain values: a header (`MidgarSidebarHeader`: a name, a line under it, an avatar of initials in the accent's gradient or the app's own picture), sections (`MidgarSidebarSection`, the first usually untitled; titled ones fold, and the folds are remembered), and a footer (`MidgarSidebarFooter`, such as the version). Every item (`MidgarSidebarItem`) has an id that is unique in the whole sidebar, a kind and an access:

- `.row`: a symbol, a title and an optional badge (a count or a word), as the iPad's sidebar rows are. `MidgarSidebarItem.row("home", title:symbol:badge:)` makes one. `art:` draws a picture in place of the symbol, in an app icon's shape, as the iPad's sidebar draws an app's own icon; the symbol stands in until the picture arrives.
- `.lead`: the one thing to do next, as a card at the top: a still with a progress track, an action ("▶ Resume"), a title and a detail. The still is wide (`shape: .wide`, a film's frame) or `.square` (a song's cover), and `placeholderSymbol` shows a mark on it until a picture arrives, or for good when there is none.
- `.status`: something that runs on its own, at a glance: a tile with a health dot (`asking`, `good`, `trouble`), a title, a status that can turn red (`isAlarming`) and tallies that wrap only between each other.
- `.offer`: what a purchase or a setup brings: a tile, a title, a line and an action in the accent.
- `.locked(feature:)` on any kind marks it with a lock and says "Films, with Crucible Pro" to VoiceOver (`purchaseName` in the configuration). A tap on it goes to `sidebar(_:didSelectLocked:)`, where the app offers the purchase leading with that feature and, once bought, goes where the item goes. Locked items are the funnel: what a buyer gets, shown where a person already reaches for it, never a nag.

Pictures (`MidgarSidebarArt`) are keys the delegate turns into images, asynchronously, so the content stays `Sendable` and `Hashable`. A reload with the same structure redraws only the items that changed (`redrawn(since:)`); a new structure is applied without animation.

## Wiring it in UIKit

An app owns one per window, hosted by the controller that holds its stacks (a tab bar controller or a split view):

```swift
sidebar = MidgarSidebar(host: self, configuration: MidgarSidebarConfiguration(purchaseName: "Crucible Pro", isStaged: { Staging.isActive }))
sidebar.delegate = self
sidebar.install()                 // viewDidLoad
sidebar.warm(); sidebar.peekWhenDue()  // viewDidAppear
sidebar.offerButton(on: screen)   // each stack's first screen, as it appears
sidebar.widthChanged()            // the width class changed
sidebar.leave()                   // the app goes somewhere by its own hand
sidebar.reload()                  // what it lists changed
```

The delegate (`MidgarSidebarDelegate`) gives the content, the id standing for where the person is, and the screen in front while the sidebar may open over it (nil anywhere else), and hears selections once the panel is already on its way out. `sidebarYieldsToSystem` returns `MidgarSidebar.systemSidebarRule(traits)` for an app whose wide windows have a sidebar of the system's own (an iPad, and from iOS 27 a wide iPhone window), or `padRule` for one whose iPad keeps its own layout. `MidgarSidebarSwipe` picks the swipe: `edgeAndContent` (the default), `edgeOnly` for screens full of things that drag, or `none` for the button alone.

## Wiring it in SwiftUI

Apply `midgarSidebar` once, at the app's root view; it installs one sidebar on the window's root view controller (a second application logs an error and adds nothing) and does nothing on an iPad or off iOS:

```swift
NavigationStack(path: $path) { Home().toolbar { ToolbarItem(placement: .topBarLeading) { MidgarSidebarButton(isOpen: $isOpen) } } }
    .midgarSidebar(content: { outline.content(model) }, standing: place, isAtRoot: path.isEmpty, isOpen: $isOpen,
                   onSelect: go, onLocked: { paywall = .init(leading: $0) }, art: { await stills.cgImage($0) })
```

`content` is read whenever the panel rests and whenever the view updates, `isAtRoot: false` puts an open panel away at once and refuses to open it, and `isOpen` follows the panel both ways. The swipe defaults to the left edge only. `MidgarSidebarHostTests` cover the binding, the root rule and a second application; `Examples/MidgarDemo` runs this shell with `MIDGAR_DEMO_SHELL=swiftui` (`MIDGAR_DEMO_DEPTH=1` starts one screen in).

## What it does by itself

- The panel follows the finger point for point, gives way with growing resistance past open, and leaves the finger at the finger's own speed on a spring (`MidgarDrawerMotion`), so a flick throws it and a slow drag sets it down; a touch catches it in flight. It lands with a thud as hard as it was thrown (`MidgarHaptics.thud(strength:)`).
- Shut, the panel sits past the edge already drawn, so the first frame of a swipe has nothing to build.
- The first time the first screen rests in front of someone who has never opened it, the panel comes a little way out and goes back, once per install (`foundKey`), never in a staged launch (the app's `isStaged`, such as a demo or screenshot world, or `MIDGAR_SIDEBAR` set), so the swipe is found without being taught.
- Glass is Liquid Glass from iOS 26 (`MidgarGlass`), a blur before; the shade, corners and widths are `MidgarSidebarStyle`'s. The glass is the system's own, untinted and unfrosted, as an iPad's floating sidebar is: a tint takes over the panel (Liquid Glass turns any hue in it vivid, a cream surface butter yellow, and white or black near opaque), and a sheet of the surface laid over it hides the refraction and the edge light that make it glass. The theme's surface fills the panel only where there is no Liquid Glass.
- VoiceOver reads every card as one element, a locked one with what unlocks it, a row with its badge as its value, a lead with its detail (or how far in), the header's name once (its label, then the name only when the label is something else, then the line under it), and a section's name as a heading that says whether it is folded (iOS 18). The shade that closes the panel comes last. Escape, VoiceOver's or a hardware keyboard's, shuts the panel, and focus returns to the screen's bar. Voice Control answers to each item's title, and to a lead's or an offer's action.
- Every piece of type, the header's too, follows Dynamic Type all the way up. At the accessibility text sizes a card stacks its parts (the still or the tile above the text, no chevron) and its lines wrap as far as they need; the header stacks its avatar, grown with the text, above its name and line, and rides at the top of the list instead of standing still above it, so it scrolls away rather than holding the panel. Increase Contrast deepens the cards' wells, and Differentiate Without Colour puts a tick, an exclamation mark or an ellipsis in a status's health dot.
- In a right-to-left language the panel floats inside the right edge, the edge swipe listens there, a swipe to the left opens it, and a rail scrolled to its start (its right end) lets that swipe go.

## Proof

Launch a Debug build with `MIDGAR_SIDEBAR` set and, two seconds after the panel is built, it does by itself: `open`, `peek` (the first look, without using it up), `end` (open and scrolled to its end; it and `open` log what VoiceOver reads on screen as `Sidebar reads: Close | Flaccy, Trial · 5 days left | Home, selected | …`), `drag` (pulled open and pushed shut as a finger would, logged as `Sidebar drag: <name>, N frames, N late, worst N ms, spring N frames, N late, worst N ms`), or an item's id (opened, then that item followed as a tap would). Film pace (`MidgarFilmPace`) slows all of it.

`MidgarSidebarGallery.swift` is the sidebar on its own: a Debug-only screen with the panel open over stripes holding an item of every kind, in a `MidgarSidebarLook` (appearance, text size, writing direction, contrast, folds). Xcode's canvas shows it as seven previews (every kind, dark, largest text, right to left, increased contrast, folded, on its side), so a change can be judged in every look without an app.

`MidgarSidebarRenderTests` draws that same gallery screen, upright, on its side and folded, at its end, at the largest text size, right to left, with Increase Contrast and with the health glyphs, light and dark, and a square lead without its picture, to `MIDGAR_SNAPSHOT_DIR` (`TEST_RUNNER_MIDGAR_SNAPSHOT_DIR` through `xcodebuild`); look at the pictures. It also checks what VoiceOver reads down the open panel, the headings' folded state, Voice Control's names, VoiceOver's escape, every card and the header stacking at the largest size, the header riding in the list and its type and avatar fully grown, the panel's side in each writing direction and the rails' start in each.

`Examples/MidgarDemo`'s `SidebarAccessibilityTests` open the demo's sidebar as a person does and run Xcode's accessibility audit over the panel (descriptions, hit areas, Dynamic Type, clipped text, contrast, traits) in light, dark, at the largest text size and right to left, then drag it open from the leading edge in both directions and shut it with a tap beside it (a simulator without a hardware keyboard drops a typed Escape, so `MidgarSidebarHostTests` send Escape's key command through the responder chain instead): `xcodegen generate` in the demo, then `xcodebuild test -scheme MidgarPortalDemo -only-testing:MidgarDemoUITests` on a simulator (`MIDGAR_DEMO_STAGED` keeps the first look out of the way). `ThemeTests` cover the theme's announcement and the colour bridge. `MidgarDrawerMotionTests` and `MidgarSidebarContentTests` cover the motion and the content.
