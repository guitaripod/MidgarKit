#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import MidgarUI

/// The SwiftUI host in a real window: `isOpen` opens and shuts the panel, the panel shutting itself writes `isOpen`
/// back, nothing opens away from the root, and a modifier applied twice still makes one sidebar.
@Suite(.serialized) @MainActor struct MidgarSidebarHostTests {
    @Observable @MainActor final class Shell {
        var isOpen = false
        var isAtRoot = true
    }

    struct Screen: View {
        @Bindable var shell: Shell
        var twice = false

        var body: some View {
            let screen = Color.clear.sidebar(shell)
            if twice {
                screen.sidebar(shell)
            } else {
                screen
            }
        }
    }

    @Test func isOpenOpensAndShutsThePanelAndThePanelWritesItBack() async throws {
        let shell = Shell()
        let (window, overlays) = try await show(Screen(shell: shell))
        defer { window.isHidden = true }
        let overlay = try #require(overlays().first)
        #expect(overlay.place == 0)

        shell.isOpen = true
        try await settle()
        #expect(overlay.place == 1)

        shell.isOpen = false
        try await settle()
        #expect(overlay.place == 0)

        shell.isOpen = true
        try await settle()
        overlay.onDismiss?()
        try await settle()
        #expect(overlay.place == 0)
        #expect(shell.isOpen == false)
    }

    /// The open panel takes the keyboard, and Escape's command, found from there up the responder chain as a key press
    /// finds it, shuts the panel and lets the keyboard go back.
    @Test func escapeOnAKeyboardShutsTheOpenPanel() async throws {
        let shell = Shell()
        let (window, overlays) = try await show(Screen(shell: shell))
        defer { window.isHidden = true }
        let overlay = try #require(overlays().first)
        shell.isOpen = true
        try await settle()
        #expect(overlay.isFirstResponder)
        let escape = try #require(overlay.keyCommands?.first { $0.input == UIKeyCommand.inputEscape })
        #expect(escape.wantsPriorityOverSystemBehavior)
        let action = try #require(escape.action)
        let target = try #require(overlay.target(forAction: action, withSender: escape) as? UIResponder)
        #expect(target === overlay)
        _ = target.perform(action, with: escape)
        try await settle()
        #expect(overlay.place == 0)
        #expect(shell.isOpen == false)
        #expect(!overlay.isFirstResponder)
    }

    @Test func nothingOpensAwayFromTheRootAndIsOpenSaysSo() async throws {
        let shell = Shell()
        let (window, overlays) = try await show(Screen(shell: shell))
        defer { window.isHidden = true }
        shell.isAtRoot = false
        try await settle()
        shell.isOpen = true
        try await settle()
        #expect(overlays().first?.place == 0)
        #expect(shell.isOpen == false)
    }

    @Test func aModifierAppliedTwiceMakesOneSidebar() async throws {
        let (window, overlays) = try await show(Screen(shell: Shell(), twice: true))
        defer { window.isHidden = true }
        #expect(overlays().count == 1)
    }

    private func show(_ screen: Screen) async throws -> (UIWindow, () -> [MidgarSidebarOverlayView]) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 852))
        let root = UIHostingController(rootView: screen)
        window.rootViewController = root
        window.makeKeyAndVisible()
        try await settle()
        return (window, { root.view.subviews.compactMap { $0 as? MidgarSidebarOverlayView } })
    }

    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(900))
    }
}

@MainActor
private extension View {
    func sidebar(_ shell: MidgarSidebarHostTests.Shell) -> some View {
        midgarSidebar(
            content: { MidgarSidebarContent(sections: [MidgarSidebarSection(id: "places", items: [.row("home", title: "Home", symbol: "house")])]) },
            standing: "home",
            isAtRoot: shell.isAtRoot,
            configuration: MidgarSidebarConfiguration(peeks: false),
            isOpen: Binding(get: { shell.isOpen }, set: { shell.isOpen = $0 }),
            onSelect: { _ in },
            onLocked: { _ in }
        )
    }
}
#endif
