import SwiftUI

/// The settings screen of a Midgar app: the cards on top, then sections of rows. The Midgar portal's card comes first and the bug board's under it.
/// Put it in a `NavigationStack`; it sets the navigation title itself.
public struct MidgarSettings<PortalCard: View>: View {
    private let title: String
    private let sections: [MidgarSettingsSection]
    private let portalCard: PortalCard

    @Environment(\.midgarTheme) private var theme
    @StateObject private var model = MidgarSettingsModel()

    public init(
        title: String? = nil,
        sections: [MidgarSettingsSection],
        @ViewBuilder portalCard: () -> PortalCard
    ) {
        self.title = title ?? MidgarUIStrings.settings
        self.sections = sections
        self.portalCard = portalCard()
    }

    public var body: some View {
        screen
            .midgarSettingsBackground(theme)
            .onAppear { model.engine.refresh() }
            .midgarToast(toastBinding)
            .alert(pendingTitle, isPresented: pendingBinding) {
                Button(pendingConfirmTitle, role: .destructive) { model.engine.beginConfirmedAction() }
                Button(MidgarUIStrings.cancel, role: .cancel) { model.engine.cancelPending() }
            } message: {
                Text(verbatim: model.state.pending?.confirmation.message ?? "")
            }
            .alert(MidgarUIStrings.failureTitle, isPresented: failureBinding) {
                Button(MidgarUIStrings.ok, role: .cancel) { model.engine.dismissFailure() }
            } message: {
                Text(verbatim: model.state.failureMessage ?? "")
            }
    }

    /// The rows themselves: on Apple TV the layout of the television's own Settings, which draws its title itself,
    /// and everywhere else a list under the navigation title.
    @ViewBuilder
    private var screen: some View {
        #if os(tvOS)
        MidgarSettingsTVLayout(title: title, sections: sections, portalCard: portalCard, model: model)
        #else
        list
            .navigationTitle(title)
        #endif
    }

    private var list: some View {
        #if os(macOS)
        macForm
        #else
        List { groups }
            .midgarSettingsListStyle()
            .midgarHidingListBackground()
        #endif
    }

    #if os(macOS)
    /// A Mac's settings are a grouped form on the form's own background, as System Settings is, so the groups stand out in the dark too. A Mac list gives a section's footer the height of one line and cuts the rest off.
    private var macForm: some View {
        Form { groups }
            .formStyle(.grouped)
    }
    #endif

    @ViewBuilder
    private var groups: some View {
        if PortalCard.self != EmptyView.self {
            Section {
                VStack(spacing: 12) { portalCard }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
        }
        ForEach(sections) { section in
            Section {
                ForEach(section.rows) { row in
                    MidgarSettingsRowView(
                        row: row,
                        isBusy: model.state.busyRowIDs.contains(row.id),
                        revision: model.state.revision,
                        engine: model.engine
                    )
                }
            } header: {
                header(of: section)
            } footer: {
                if let footer = section.footer {
                    Text(verbatim: footer)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .midgarFooterAlignment()
                }
            }
        }
    }

    @ViewBuilder
    private func header(of section: MidgarSettingsSection) -> some View {
        if let title = section.title {
            if section.keepsTitleCase {
                Text(verbatim: title).textCase(nil)
            } else {
                Text(verbatim: title)
            }
        }
    }

    private var pendingTitle: String {
        model.state.pending?.confirmation.title ?? ""
    }

    private var pendingConfirmTitle: String {
        model.state.pending?.confirmation.confirmTitle ?? ""
    }

    private var pendingBinding: Binding<Bool> {
        Binding(get: { model.state.pending != nil }, set: { if !$0 { model.engine.cancelPending() } })
    }

    private var failureBinding: Binding<Bool> {
        Binding(get: { model.state.failureMessage != nil }, set: { if !$0 { model.engine.dismissFailure() } })
    }

    private var toastBinding: Binding<MidgarToast?> {
        Binding(get: { model.state.toast }, set: { if $0 == nil { model.engine.dismissToast() } })
    }
}

/// Owns the engine for a SwiftUI settings screen and republishes its state. The engine reports to the model through a weak reference, so the two never keep each other alive; the package targets iOS 16, which predates `@Observable`.
@MainActor
final class MidgarSettingsModel: ObservableObject {
    let engine: MidgarSettingsEngine
    @Published private(set) var state: MidgarSettingsEngine.State

    init(engine: MidgarSettingsEngine = MidgarSettingsEngine()) {
        self.engine = engine
        self.state = engine.state
        engine.onChange = { [weak self] state in self?.state = state }
    }
}

extension MidgarSettings where PortalCard == EmptyView {
    public init(title: String? = nil, sections: [MidgarSettingsSection]) {
        self.init(title: title, sections: sections) { EmptyView() }
    }
}

extension View {
    /// The theme's own background, except on Vision Pro, where the window's glass is the background and an opaque one would stand in it as a slab.
    @ViewBuilder
    fileprivate func midgarSettingsBackground(_ theme: MidgarTheme) -> some View {
        #if os(visionOS)
        self
        #else
        background(theme.background.color)
        #endif
    }

    /// Lets the screen's own background show through the list, where the platform allows it.
    @ViewBuilder
    fileprivate func midgarHidingListBackground() -> some View {
        #if os(tvOS)
        self
        #else
        scrollContentBackground(.hidden)
        #endif
    }

    /// Inset grouped lists where the platform has them, the closest list style elsewhere.
    @ViewBuilder
    fileprivate func midgarSettingsListStyle() -> some View {
        #if os(iOS) || os(visionOS)
        listStyle(.insetGrouped)
        #elseif !os(macOS)
        listStyle(.grouped)
        #else
        self
        #endif
    }

    /// A Mac's grouped form sets footers at its trailing edge; words that run over several lines read from the leading one.
    @ViewBuilder
    fileprivate func midgarFooterAlignment() -> some View {
        #if os(macOS)
        multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        #else
        self
        #endif
    }
}
