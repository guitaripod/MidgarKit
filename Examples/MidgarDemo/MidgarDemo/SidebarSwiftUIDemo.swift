import MidgarKit
import SwiftUI

/// The demo's SwiftUI shell (`MIDGAR_DEMO_SHELL=swiftui`): a stack two screens deep under the sidebar, which opens at
/// its root only, so a left-edge swipe one screen in goes back instead. `MIDGAR_DEMO_DEPTH=1` launches one screen in.
struct SidebarSwiftUIDemo: View {
    @State private var path: [Int] = []
    @State private var isOpen = false
    @State private var place = "home"
    @State private var isUnlocked = false
    @State private var downloads = 3
    @State private var offered: MidgarSidebarItem?

    var body: some View {
        NavigationStack(path: $path) {
            SidebarSwiftUIDemoList(title: title, depth: 0)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        MidgarSidebarButton(isOpen: $isOpen)
                    }
                }
                .navigationDestination(for: Int.self) { depth in
                    SidebarSwiftUIDemoList(title: "\(title) \(depth)", depth: depth)
                }
        }
        .midgarSidebar(
            content: { SidebarDemoOutline.content(isUnlocked: isUnlocked, downloads: downloads) },
            standing: place,
            isAtRoot: path.isEmpty,
            configuration: MidgarSidebarConfiguration(swipe: .edgeOnly, purchaseName: "Midgar Demo Pro"),
            isOpen: $isOpen,
            onSelect: go,
            onLocked: { offered = $0 },
            onHeader: { path = [1] },
            onFooter: { path = [1] },
            art: { _ in SidebarDemoOutline.still() }
        )
        .confirmationDialog("Midgar Demo Pro", isPresented: isOffering, titleVisibility: .visible, presenting: offered) { item in
            Button("Unlock") { unlock(item) }
            Button("Not Now", role: .cancel) {}
        } message: { item in
            Text("Leads with \(item.lockedFeature), then goes to \(item.title).")
        }
        .onAppear {
            guard ProcessInfo.processInfo.environment["MIDGAR_DEMO_DEPTH"] == "1", path.isEmpty else { return }
            path = [1]
        }
    }

    private var title: String {
        SidebarDemoOutline.content(isUnlocked: isUnlocked, downloads: downloads).item(place)?.title ?? "Home"
    }

    private var isOffering: Binding<Bool> {
        Binding(get: { offered != nil }, set: { if !$0 { offered = nil } })
    }

    private func go(_ item: MidgarSidebarItem) {
        if case .row = item.kind {
            if item.id == "downloads" { downloads = 0 }
            place = item.id
            path = []
        } else {
            path = [1]
        }
    }

    private func unlock(_ item: MidgarSidebarItem) {
        isUnlocked = true
        go(item)
    }
}

/// A screen of the stack: a long list whose first row goes one screen further in.
private struct SidebarSwiftUIDemoList: View {
    let title: String
    let depth: Int

    var body: some View {
        List {
            if depth < 2 {
                NavigationLink("One screen further in", value: depth + 1)
            }
            ForEach(1...40, id: \.self) { row in
                Text("\(title) \(row)")
            }
        }
        .navigationTitle(title)
    }
}

private extension MidgarSidebarItem {
    var lockedFeature: String {
        guard case .locked(let feature) = access else { return title }
        return feature
    }
}
