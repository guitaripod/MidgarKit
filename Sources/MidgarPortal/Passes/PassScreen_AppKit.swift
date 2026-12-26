#if canImport(AppKit) && !canImport(UIKit)
import AppKit
import MidgarOffers
import MidgarStage
import MidgarUI
import SwiftUI

/// The Mac's pass pages: the ring, what it says in words, and under it the passes, the form, or the apps to pick from.
@available(macOS 14.0, *)
struct PassScreen: View {
    @ObservedObject var desk: PassDesk
    @FocusState private var isNaming: Bool

    static let size = CGSize(width: 460, height: 660)
    private static let warning = Color(red: 1, green: 0.72, blue: 0.42)

    var body: some View {
        VStack(spacing: 0) {
            bar
            ScrollView {
                VStack(spacing: 18) {
                    PassRing(look: desk.ring, laps: desk.laps)
                        .frame(height: desk.page == .send ? 170 : 250)
                        .accessibilityHidden(true)
                    page
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 28)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color(PortalColor.space))
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.25), value: desk.page)
        .onAppear { desk.open() }
    }

    private var bar: some View {
        ZStack {
            Text(title)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            HStack {
                if goesBack { round("chevron.left", PassStrings.title) { desk.goBack() } }
                Spacer()
                if !isAnswering {
                    round("xmark", MidgarStrings.close) { desk.onClose?() }
                        .keyboardShortcut(.cancelAction)
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
    }

    private var title: String {
        switch desk.page {
        case .owner: desk.isAfterPurchase ? "" : PassStrings.title
        case .send: PassStrings.whoFor
        case .pick: PassStrings.pick
        case .picked, .invitation, .welcome: ""
        }
    }

    private var goesBack: Bool {
        switch desk.page {
        case .send, .pick: true
        default: false
        }
    }

    /// Whether somebody's pass waits for a yes or a no, which the page's own buttons give.
    private var isAnswering: Bool {
        guard case .invitation = desk.page else { return false }
        return desk.passes.invitation != nil
    }

    @ViewBuilder
    private var page: some View {
        switch desk.page {
        case .owner: owner
        case .send: form
        case .pick(let pass): picker(pass)
        case .picked(let app): picked(app)
        case .invitation(let invitation): invited(invitation)
        case .welcome(let until): welcome(until)
        }
    }

    // MARK: The owner

    private var owner: some View {
        let page = desk.owner
        return VStack(spacing: 18) {
            words(page.headline, page.body, note: page.note)
            complaint
            VStack(spacing: 10) {
                if let ready = page.ready {
                    wide(PassStrings.pick, isFirst: true) { desk.startPicking(ready) }
                }
                if page.canSend {
                    wide(PassStrings.send, isFirst: page.ready == nil) { desk.startSending() }
                }
            }
            if !page.rows.isEmpty {
                VStack(spacing: 0) {
                    ForEach(page.rows) { row in
                        pass(row)
                        if row.id != page.rows.last?.id { Divider().overlay(Color.white.opacity(0.12)).padding(.leading, 16) }
                    }
                }
                .background(ground)
            }
        }
    }

    private func pass(_ row: PassPage.Row) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(row.name)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text(row.line)
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundStyle(row.isReady ? accent : .white.opacity(0.62))
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            if row.isReady {
                small(PassStrings.pick) { desk.startPicking(row.id) }
            } else if row.link != nil || row.isWaiting {
                Menu {
                    if let link = row.link {
                        Button(PassStrings.sendAgain, systemImage: "square.and.arrow.up") { desk.onShare?(link) }
                    }
                    Button(PassStrings.takeBack, systemImage: "arrow.uturn.backward") { desk.takeBack(row.id) }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: 16))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel(row.name)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    // MARK: Sending one

    private var form: some View {
        VStack(alignment: .leading, spacing: 8) {
            field(PassStrings.name, $desk.friend).focused($isNaming)
            hint(PassStrings.onlyYou)
            field(PassStrings.yourName, $desk.giver).padding(.top, 14)
            hint(PassStrings.theyRead)
            complaint
            wide(PassStrings.send, isFirst: true) { desk.send() }.padding(.top, 14)
        }
        .onAppear { isNaming = true }
    }

    private func field(_ name: String, _ text: Binding<String>) -> some View {
        TextField(name, text: text)
            .textFieldStyle(.plain)
            .font(.system(size: 15, weight: .regular, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 42)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.08)))
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .regular, design: .rounded))
            .foregroundStyle(.white.opacity(0.6))
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Picking an app

    private func picker(_ pass: MidgarPass) -> some View {
        VStack(spacing: 18) {
            words(PassStrings.pick, pass.label.map { PassStrings.hasKept($0, PassHost.name) } ?? PassStrings.friendHasKept(PassHost.name))
            complaint
            if let chosen = desk.chosen {
                wide(PassStrings.take(chosen.shortName), isFirst: true) { desk.take(chosen) }
            }
            VStack(spacing: 0) {
                ForEach(desk.apps) { app in
                    choice(app)
                    if app.id != desk.apps.last?.id { Divider().overlay(Color.white.opacity(0.12)).padding(.leading, 74) }
                }
            }
            .background(ground)
        }
    }

    private func choice(_ app: MidgarApp) -> some View {
        Button {
            desk.chosen = app
        } label: {
            HStack(spacing: 14) {
                YourMidgarIcon(app: app, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.shortName)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    if let line = app.tagline ?? app.genre {
                        Text(line)
                            .font(.system(size: 13, weight: .regular, design: .rounded))
                            .foregroundStyle(.white.opacity(0.62))
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(accent)
                    .opacity(desk.chosen?.id == app.id ? 1 : 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(desk.chosen?.id == app.id ? [.isButton, .isSelected] : .isButton)
    }

    private func picked(_ app: MidgarApp) -> some View {
        VStack(spacing: 22) {
            words(PassStrings.nowYours(app.shortName), PassStrings.yoursEverywhere)
            VStack(spacing: 10) {
                wide(PassStrings.appStore, isFirst: true) { NSWorkspace.shared.open(app.storeURL) }
                wide(PassStrings.done, isFirst: false) { desk.onClose?() }
            }
        }
    }

    // MARK: The pass somebody sent

    private func invited(_ invitation: MidgarPassInvitation) -> some View {
        let app = PassHost.name
        let gets = invitation.giver.map(PassStrings.gets) ?? PassStrings.friendGets
        let open = invitation.days.map { PassStrings.everythingIsOpen(for: PassPage.days($0)) }
        return VStack(spacing: 22) {
            words(invitation.giver.map { PassStrings.isLending($0, app) } ?? PassStrings.someoneIsLending(app), [open, gets].compactMap { $0 }.joined(separator: "\n\n"))
            complaint
            VStack(spacing: 10) {
                if desk.passes.invitation != nil {
                    wide(PassStrings.start, isFirst: true) { desk.accept() }
                    wide(PassStrings.notNow, isFirst: false) { desk.decline() }
                } else {
                    wide(PassStrings.done, isFirst: true) { desk.onClose?() }
                }
            }
        }
    }

    private func welcome(_ until: Date?) -> some View {
        VStack(spacing: 22) {
            words(until.map { PassStrings.isYours(until: PassPage.day($0)) } ?? PassHost.name, "")
            wide(PassStrings.done, isFirst: true) { desk.onClose?() }
        }
    }

    // MARK: Pieces

    private var accent: Color {
        Color(red: PassHost.color.red, green: PassHost.color.green, blue: PassHost.color.blue)
    }

    private var ground: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.07))
    }

    private func words(_ headline: String, _ body: String, note: String? = nil) -> some View {
        VStack(spacing: 6) {
            Text(headline)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            if let note {
                Text(note)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.62))
            }
            if !body.isEmpty {
                VStack(spacing: 12) {
                    ForEach(body.components(separatedBy: "\n\n"), id: \.self) { part in
                        BalancedLines {
                            Text(part)
                                .font(.system(size: 14, weight: .regular, design: .rounded))
                                .foregroundStyle(.white.opacity(0.74))
                        }
                    }
                }
                .padding(.top, 4)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var complaint: some View {
        if let problem = desk.problem {
            Text(problem)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Self.warning)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// A button over the whole width. The first one is lit and answers the Return key.
    @ViewBuilder
    private func wide(_ title: String, isFirst: Bool, _ action: @escaping () -> Void) -> some View {
        let own = PassHost.color
        let tint = isFirst ? PortalColor(r: own.red, g: own.green, b: own.blue) : PortalColor(r: 0.16, g: 0.17, b: 0.24)
        let button = Button(action: action) {
            StorePillLabel(title: title, tint: tint, isWide: true)
                .opacity(desk.isWorking && isFirst ? 0 : 1)
                .overlay { if desk.isWorking, isFirst { ProgressView().controlSize(.small) } }
        }
        .buttonStyle(.plain)
        .disabled(desk.isWorking)
        if isFirst { button.keyboardShortcut(.defaultAction) } else { button }
    }

    private func small(_ title: String, _ action: @escaping () -> Void) -> some View {
        let own = PassHost.color
        return Button(action: action) { StorePillLabel(title: title, tint: PortalColor(r: own.red, g: own.green, b: own.blue)) }
            .buttonStyle(.plain)
            .fixedSize()
    }

    private func round(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.white.opacity(0.12)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
#endif
