# Tabs

One description of where an app can go, and everything that lists it: the tab bar, the iPad's and the Mac's system sidebar, and the rows of the [phone's sidebar](../Sidebar/README.md). An app writes each place once; moving a tab is one line.

```swift
static let map = MidgarTabMap(
    bar: [home.id, activity.id, kaiku.id, live.id, picture.id],
    places: [home, activity, live, picture, money, kaiku, crystarium],
    sections: [MidgarPlaceSection(insights, places: [people, records])],
    parents: [records.id: picture.id]
)
```

- **`MidgarPlace`** is a tab, a sidebar row and a phone row at once: an id, a title, a symbol, and where they apply the symbol of a tab in front and a colour for the phone's row.
- **`MidgarTabMap`** says which places the bar holds and in which order (`bar`, five at most), what the sidebar lists under them (`rest`, in the order of `places`), the sections it folds, and for a place that belongs on another tab than the first the tab it opens on (`parents`). `route(to:)` answers with the tab to show and what to push on it when there is no sidebar. `problems` lists what is wrong with a map (an id twice, a tab nobody described, a parent that is no tab, more than five tabs); an app's test expects it to be empty.
- **`MidgarTabs`** runs a `UITabBarController` from a map (iOS 18 and later, Mac Catalyst too). The app passes one function that makes the screen of an id and one that wraps it in a navigation stack. `fit(withSidebar:)` lists the sidebar's rows in a window with room and only the tabs in one without, and keeps the place in front across the change: a row's screen goes on as a page over its tab when the window narrows and returns to its row when it widens. `show(_:)` goes to a place either way. `describe(_:title:subtitle:image:)` gives a row its line and picture, `list(_:in:)` changes what a section holds, such as every app after a refresh.

An app whose sidebar is its own (Flaccy, Solar Beam, Embr, Pay Day) takes the pieces under it: `UITab(place) { screen }`, `UITab(row:)` for a row that opens something without being a place to stay, `UITabGroup(sidebarSection:children:)`, `UITabGroup.list(_:)` and `UITabBarController.show(tabs:)`, which touch the system's list only when it changed, and `hasRoomForSidebar` and `isSidebarOut`.

## Moving a tab

Change `bar` in the app's map. The place that leaves the bar becomes a row of the sidebars at its position in `places`, and keeps its links. Then change what names the tabs outside the app: its README, its store pictures.

## Traps

- UIKit raises when `reconfigureItem` is called for a tab the sidebar does not list yet; list first, reconfigure after. `MidgarTabs` does; the `show` closure of `list(_:id:make:show:)` runs before the rows are listed, so it only sets values.
- Assigning `tabs` or `children` anew rebuilds every row and drops the selection, which is why the helpers compare first.
- A target with `MemberImportVisibility` needs `import MidgarUI` wherever it reads a place's `title` or `symbol`, not only where the map is.
