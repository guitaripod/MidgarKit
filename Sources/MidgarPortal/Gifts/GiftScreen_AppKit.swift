#if canImport(AppKit) && !canImport(UIKit)
import AppKit
import MidgarOffers
import MidgarStage
import MidgarUI
import SwiftUI

/// The Mac's gift pages: the ring, what it says in words, and under it the gifts, the form, or the answer to one.
@available(macOS 14.0, *)
struct GiftScreen: View {
    @ObservedObject var desk: GiftDesk

    private static let subscriptions = URL(string: "https://apps.apple.com/account/subscriptions")!

    var body: some View {
        VStack(spacing: 0) {
            PassBar(title: title, onBack: desk.page == .form ? { desk.goBack() } : nil, onClose: desk.isAnswering ? nil : { desk.onClose?() })
            ScrollView {
                VStack(spacing: 18) {
                    PassRing(look: desk.ring, laps: desk.laps)
                        .frame(height: desk.page == .form ? 170 : 250)
                        .accessibilityHidden(true)
                    page
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 28)
            }
        }
        .frame(width: PassScreen.size.width, height: PassScreen.size.height)
        .background(Color(PortalColor.space))
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.25), value: desk.page)
        .onAppear { desk.open() }
    }

    private var title: String {
        switch desk.page {
        case .giver: StoreStrings.gifts
        case .form: GiftStrings.whoFor
        case .invitation, .welcome: ""
        }
    }

    @ViewBuilder
    private var page: some View {
        switch desk.page {
        case .giver: giver
        case .form: form
        case .invitation(let invitation): invited(invitation)
        case .welcome(let isSubscribed): welcome(isSubscribed)
        }
    }

    // MARK: The giver

    private var giver: some View {
        let content = desk.content
        return VStack(spacing: 18) {
            PassWords(headline: content.headline, text: content.body, note: content.note)
            PassComplaint(text: desk.problem)
            if let action = content.action { wide(action, isFirst: true) { desk.start() } }
            list(content.given, titled: content.givenTitle)
            list(content.received, titled: nil)
        }
    }

    @ViewBuilder
    private func list(_ rows: [GiftPage.Row], titled title: String?) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if let title {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.62))
                        .accessibilityAddTraits(.isHeader)
                        .padding(.leading, 16)
                }
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        PassRowView(name: row.name, line: row.line) {
                            if let link = row.link {
                                Button { desk.onShare?(link) } label: { Image(systemName: "square.and.arrow.up").font(.system(size: 15)) }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(.white.opacity(0.7))
                                    .help(PassStrings.sendAgain)
                                    .accessibilityLabel("\(PassStrings.sendAgain), \(row.name)")
                            }
                        }
                        if row.id != rows.last?.id { Divider().overlay(Color.white.opacity(0.12)).padding(.leading, 16) }
                    }
                }
                .background(PassPieces.ground)
            }
        }
    }

    private var form: some View {
        PassFields(friend: $desk.friend, giver: $desk.giver, theyRead: GiftStrings.theyRead) {
            PassComplaint(text: desk.problem)
            wide(desk.content.pay ?? "", isFirst: true) { desk.give() }.padding(.top, 14)
            PassHint(text: GiftStrings.linkStays)
        }
    }

    // MARK: The friend

    private func invited(_ invitation: MidgarGiftInvitation) -> some View {
        let app = PassHost.name
        return VStack(spacing: 22) {
            PassWords(
                headline: invitation.giver.map { GiftStrings.gave($0, app) } ?? GiftStrings.someoneGave(app),
                text: [GiftStrings.everythingIsYours, invitation.isSubscribed ? GiftStrings.stillPays : nil].compactMap { $0 }.joined(separator: "\n\n")
            )
            PassComplaint(text: desk.problem)
            VStack(spacing: 10) {
                if desk.isAnswering {
                    wide(GiftStrings.open, isFirst: true) { desk.accept() }
                    wide(PassStrings.notNow, isFirst: false) { desk.decline() }
                } else {
                    wide(PassStrings.done, isFirst: true) { desk.onClose?() }
                }
            }
        }
    }

    private func welcome(_ isSubscribed: Bool) -> some View {
        VStack(spacing: 22) {
            PassWords(
                headline: PassStrings.nowYours(PassHost.name),
                text: [GiftStrings.isOpen, isSubscribed ? GiftStrings.cancelNow : nil].compactMap { $0 }.joined(separator: "\n\n")
            )
            VStack(spacing: 10) {
                wide(PassStrings.done, isFirst: true) { desk.onClose?() }
                if isSubscribed { wide(GiftStrings.subscriptions, isFirst: false) { NSWorkspace.shared.open(Self.subscriptions) } }
            }
        }
    }

    private func wide(_ title: String, isFirst: Bool, _ action: @escaping () -> Void) -> some View {
        PassWideButton(title: title, isFirst: isFirst, isWorking: desk.isWorking, action: action)
    }
}
#endif
