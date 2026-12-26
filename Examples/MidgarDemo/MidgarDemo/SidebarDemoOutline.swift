import CoreGraphics
import MidgarKit

/// What the demo's sidebar lists, the same in its UIKit and its SwiftUI shell: an item of every kind, two rows and an
/// offer behind "Midgar Demo Pro", tinted and tiled symbols, a shelf of covers and rows of media, each picture handed
/// over far larger than it shows, as an app's own artwork is.
@MainActor
enum SidebarDemoOutline {
    static func content(isUnlocked: Bool, downloads: Int) -> MidgarSidebarContent {
        let collections: MidgarSidebarItem.Access = isUnlocked ? .open : .locked(feature: "Collections")
        return MidgarSidebarContent(
            header: MidgarSidebarHeader(name: "Midgar Demo", subtitle: "Every kind of item"),
            sections: [
                MidgarSidebarSection(id: "places", items: [
                    MidgarSidebarItem(id: "resume", kind: .lead(MidgarSidebarLead(action: "Resume", title: "The Long Dusk", detail: "Chapter 3 · 12 min left", progress: 0.42, art: MidgarSidebarArt("dusk")))),
                    .row("home", title: "Home", symbol: "house"),
                    .row("portal", title: "Portal", symbol: "square.grid.2x2"),
                    .row("downloads", title: "Downloads", symbol: "arrow.down.circle", badge: downloads > 0 ? "\(downloads)" : nil,
                         tint: MidgarColor(hex: 0x30D158), isLive: downloads > 0),
                    .row("live", title: "Live", symbol: "antenna.radiowaves.left.and.right", badge: "Beta", tint: MidgarColor(hex: 0xE50914)),
                ]),
                MidgarSidebarSection(id: "recent", title: "Recently Played", items: [
                    .shelf("recent", title: "Recently Played", items: [
                        .row("recent.1", title: "Northern Lights", symbol: "music.note", art: MidgarSidebarArt("cover.1", shape: .cover), subtitle: "Aurora", isLive: true),
                        .row("recent.2", title: "Low Tide", symbol: "music.note", art: MidgarSidebarArt("cover.2", shape: .cover), subtitle: "Harbour"),
                        .row("recent.3", title: "Night Drive", symbol: "music.note", art: MidgarSidebarArt("cover.3", shape: .cover), access: collections, subtitle: "Neon"),
                    ]),
                ]),
                MidgarSidebarSection(id: "collections", title: "Collections", items: [
                    .row("favourites", title: "Favourites", symbol: "star", access: collections),
                    .row("archive", title: "Archive", symbol: "archivebox", access: collections),
                ]),
                MidgarSidebarSection(id: "you", title: "You", items: [
                    .row("watchlist", title: "Watchlist", symbol: "bookmark.fill", tint: MidgarColor(hex: 0x6438D0), symbolStyle: .tile),
                    .row("settings", title: "Settings", symbol: "gearshape.fill", tint: MidgarColor(hex: 0x8E8E93), symbolStyle: .tile),
                ]),
                MidgarSidebarSection(id: "people", title: "Listening With", items: [
                    .row("people.ana", title: "Ana", symbol: "person.fill", art: MidgarSidebarArt("face", shape: .circle), subtitle: "Playing Northern Lights", isLive: true),
                    .row("people.film", title: "The Long Dusk", symbol: "film", art: MidgarSidebarArt("dusk", shape: .wide), subtitle: "Shared yesterday"),
                ]),
                MidgarSidebarSection(id: "service", title: "Service", items: [
                    MidgarSidebarItem(id: "server", kind: .status(MidgarSidebarStatus(symbol: "server.rack", health: .good, title: "arch", status: "Ready", tallies: ["1,284 matched", "37 written"]))),
                    MidgarSidebarItem(id: "credits", kind: .status(MidgarSidebarStatus(symbol: "creditcard", health: .trouble, title: "Credits", status: "None left", isAlarming: true))),
                    MidgarSidebarItem(id: "setup", kind: .offer(MidgarSidebarOffer(symbol: "sparkles", title: "Set up the server", body: "Free, in about two minutes.", action: "Set Up"))),
                    MidgarSidebarItem(id: "picks", kind: .offer(MidgarSidebarOffer(symbol: "wand.and.stars", title: "What to Watch", body: "Picks from your own library.", action: "Try Pro")), access: isUnlocked ? .open : .locked(feature: "What to Watch")),
                ]),
                MidgarSidebarSection(id: MidgarBugBoard.sidebarID, items: [MidgarBugBoard.sidebarItem()]),
            ],
            footer: MidgarSidebarFooter(text: "Midgar Demo 1.0", symbol: "sparkles")
        )
    }

    /// The picture for `art`: a cover in its own colour, or the dusk still.
    static func picture(_ art: MidgarSidebarArt) -> CGImage {
        switch art.key {
        case "cover.1": cover(red: 0.18, green: 0.62, blue: 0.48)
        case "cover.2": cover(red: 0.2, green: 0.38, blue: 0.75)
        case "cover.3": cover(red: 0.72, green: 0.22, blue: 0.55)
        case "face": cover(red: 0.85, green: 0.55, blue: 0.45)
        default: still()
        }
    }

    /// A stand-in cover, 1,200 pixels square like an app's own artwork, a disc on a colour.
    static func cover(red: CGFloat, green: CGFloat, blue: CGFloat) -> CGImage {
        let side = 1200
        let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: red, green: green, blue: blue, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.85))
        context.fillEllipse(in: CGRect(x: 300, y: 300, width: 600, height: 600))
        return context.makeImage()!
    }

    /// The stand-in still: a dusk gradient with a horizon.
    static func still() -> CGImage {
        let width = 320
        let height = 180
        let space = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let colors = [CGColor(red: 0.95, green: 0.63, blue: 0.34, alpha: 1), CGColor(red: 0.16, green: 0.14, blue: 0.33, alpha: 1)]
        if let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 1]) {
            context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: height), options: [])
        }
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.6))
        context.fill(CGRect(x: 0, y: 0, width: width, height: 60))
        return context.makeImage()!
    }
}
