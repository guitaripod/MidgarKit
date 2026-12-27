# MidgarMedia

What a screen that makes pictures or clips with an AI model needs to know, without a pixel of it: no UIKit, builds on Linux. `MidgarMediaUI` draws it.

- **Catalog** (`MediaCatalog`, `MediaModel`, `MediaControl`, `MediaRecipe`): the server says which models there are and what each can do, and the screen draws exactly those controls. A control is a choice, a switch, a slider or a region to paint; it has an `id` (the ones in `MediaControl.Meaning` get their translated name and symbol from `MidgarMediaUI`), a `wire` name for the request, and says when it only makes sense with a photo. An option may cost more (`price`) or leave fewer choices elsewhere (`narrows`). A control or a kind an app does not know is left out, never an error. `MediaRecipe` is what somebody chose: `price(in:)`, `ratio(in:)`, `fields(in:hasReference:)` for the request, `settled(for:)` when the model changes.
- **Queue** (`MediaQueue`, `MediaRunner`): how many are made at once and how many may wait, which one is next, stopping, retrying and putting away. `MediaRunner` runs an app's own `make` and tells it each `Change`.
- **Stream** (`MediaStreamClient`, `MediaStreamParser`, `MediaStreamUpdate`): reads mako's and OpenAI's image events off the wire, wherever the network cuts them. Sketches arrive as decoded bytes.
- **Region** (`MediaRegion`): what somebody painted over a photo, in strokes and ninths, in fractions of the photo's size.
- **Portal** (`MediaPortalDirector`): the choreography of the opening, a pure function of what is happening and the time, with its character (`MediaPortalTemper`), its colours and its haptics. Two renders never look the same, and one render always looks like itself.
- **Stage** (`MediaOpening`): where a picture stands in what the bars leave of a screen.

## A catalog

mako answers `GET /v1/images/models` with one, per app and tier:

```json
{ "models": [{ "id": "standard", "name": "Standard", "makes": "picture", "price": 1, "references": 4, "sketches": true, "seconds": 18,
  "controls": [
    { "id": "shape", "kind": "choice", "wire": "aspect_ratio", "standard": "auto", "main": true,
      "options": [{ "value": "auto" }, { "value": "9:16", "ratio": 1.78 }] },
    { "id": "background", "kind": "choice", "standard": "auto", "options": [{ "value": "auto" }, { "value": "transparent" }] },
    { "id": "region", "kind": "region", "wire": "mask", "standard": false, "needs_reference": true } ] }] }
```

Keep a copy in the app for the first launch and for a phone that is offline (PixiePocket: `PixieCatalog`). A new model or a new control is then a change on the server, not a release.
