#if os(macOS)
import AppKit
import MidgarCommerce
import SwiftUI
import Testing
@testable import MidgarCommerceUI

/// How many times something happened, on the main actor.
@MainActor
private final class Tally {
    var count = 0
}

/// Two pages, of which the first is a purchase screen. Choosing the other page and coming back makes the first appear again with its state kept, as it does when a sheet over it closes.
private struct Pages: View {
    let center: NotificationCenter
    let appearances: Tally
    let page: Int

    var body: some View {
        TabView(selection: .constant(page)) {
            Text(verbatim: "Plans")
                .onAppear { appearances.count += 1 }
                .midgarPaywallShown(from: .limit, center: center)
                .tag(0)
            Text(verbatim: "Packs").tag(1)
        }
    }
}

@MainActor
@Suite(.serialized)
struct PaywallShownTests {
    @Test func aPurchaseScreenThatAppearsAgainIsStillOneShowing() async throws {
        let center = NotificationCenter()
        let (shown, appearances) = (Tally(), Tally())
        let observer = center.addObserver(forName: MidgarPaywallMoments.shown, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated { shown.count += 1 }
        }
        defer { center.removeObserver(observer) }
        let hosting = NSHostingView(rootView: Pages(center: center, appearances: appearances, page: 0))
        hosting.frame = CGRect(x: 0, y: 0, width: 400, height: 300)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = hosting
        try await settle(hosting) { appearances.count == 1 }
        for page in [1, 0] {
            hosting.rootView = Pages(center: center, appearances: appearances, page: page)
            try await settle(hosting) { false }
        }

        #expect(appearances.count == 2)
        #expect(shown.count == 1)
    }

    /// Lays the view out until `done`, for a fifth of a second at most.
    private func settle(_ view: NSView, until done: () -> Bool) async throws {
        for _ in 0..<20 where !done() {
            view.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
#endif
