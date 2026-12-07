import CoreGraphics
import MidgarKit

/// What the demo's sidebar lists, the same in its UIKit and its SwiftUI shell: an item of every kind, two rows and an
/// offer behind "Midgar Demo Pro".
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
                    .row("downloads", title: "Downloads", symbol: "arrow.down.circle", badge: downloads > 0 ? "\(downloads)" : nil),
                    .row("live", title: "Live", symbol: "antenna.radiowaves.left.and.right", badge: "Beta"),
                ]),
                MidgarSidebarSection(id: "collections", title: "Collections", items: [
                    .row("favourites", title: "Favourites", symbol: "star", access: collections),
                    .row("archive", title: "Archive", symbol: "archivebox", access: collections),
                ]),
                MidgarSidebarSection(id: "you", title: "You", items: [
                    .row("watchlist", title: "Watchlist", symbol: "bookmark"),
                    .row("settings", title: "Settings", symbol: "gearshape"),
                ]),
                MidgarSidebarSection(id: "service", title: "Service", items: [
                    MidgarSidebarItem(id: "server", kind: .status(MidgarSidebarStatus(symbol: "server.rack", health: .good, title: "arch", status: "Ready", tallies: ["1,284 matched", "37 written"]))),
                    MidgarSidebarItem(id: "credits", kind: .status(MidgarSidebarStatus(symbol: "creditcard", health: .trouble, title: "Credits", status: "None left", isAlarming: true))),
                    MidgarSidebarItem(id: "setup", kind: .offer(MidgarSidebarOffer(symbol: "sparkles", title: "Set up the server", body: "Free, in about two minutes.", action: "Set Up"))),
                    MidgarSidebarItem(id: "picks", kind: .offer(MidgarSidebarOffer(symbol: "wand.and.stars", title: "What to Watch", body: "Picks from your own library.", action: "Try Pro")), access: isUnlocked ? .open : .locked(feature: "What to Watch")),
                ]),
            ],
            footer: MidgarSidebarFooter(text: "Midgar Demo 1.0", symbol: "sparkles")
        )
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
