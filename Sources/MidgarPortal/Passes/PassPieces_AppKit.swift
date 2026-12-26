#if canImport(AppKit) && !canImport(UIKit)
import AppKit
import MidgarStage
import MidgarUI
import SwiftUI

/// What the Mac's pages about passes and gifts are put together from.
@MainActor
enum PassPieces {
    static var own: PortalColor {
        PortalColor(r: PassHost.color.red, g: PassHost.color.green, b: PassHost.color.blue)
    }

    static var accent: Color {
        Color(own)
    }

    static var ground: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.07))
    }

    static let warning = Color(red: 1, green: 0.72, blue: 0.42)
}

/// The top of a page: what it is, the way back, and the way out.
struct PassBar: View {
    let title: String
    var onBack: (() -> Void)?
    /// Nil while somebody waits for a yes or a no, which the page's own buttons give.
    var onClose: (() -> Void)?

    var body: some View {
        ZStack {
            Text(title)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            HStack {
                if let onBack { round("chevron.left", PassStrings.title, onBack) }
                Spacer()
                if let onClose { round("xmark", MidgarStrings.close, onClose).keyboardShortcut(.cancelAction) }
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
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

/// A headline, a quiet line under it, and what it means.
struct PassWords: View {
    let headline: String
    let text: String
    var note: String?

    var body: some View {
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
            if !text.isEmpty {
                VStack(spacing: 12) {
                    ForEach(text.components(separatedBy: "\n\n"), id: \.self) { part in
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
}

/// What went wrong, in place, so nothing has to be closed before trying again.
struct PassComplaint: View {
    let text: String?

    var body: some View {
        if let text {
            Text(text)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(PassPieces.warning)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A button over the whole width. The first one is lit and answers the Return key.
struct PassWideButton: View {
    let title: String
    let isFirst: Bool
    let isWorking: Bool
    let action: () -> Void

    var body: some View {
        if isFirst { button.keyboardShortcut(.defaultAction) } else { button }
    }

    private var button: some View {
        Button(action: action) {
            StorePillLabel(title: title, tint: isFirst ? PassPieces.own : PortalColor(r: 0.16, g: 0.17, b: 0.24), isWide: true)
                .opacity(isWorking && isFirst ? 0 : 1)
                .overlay { if isWorking, isFirst { ProgressView().controlSize(.small) } }
        }
        .buttonStyle(.plain)
        .disabled(isWorking)
    }
}

struct PassSmallButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { StorePillLabel(title: title, tint: PassPieces.own) }
            .buttonStyle(.plain)
            .fixedSize()
    }
}

/// Who something was sent to, what came of it, and what can still be done about it. `isLit` marks a line that asks for a click.
struct PassRowView<Trailing: View>: View {
    let name: String
    let line: String
    var isLit = false
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(name)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text(line)
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundStyle(isLit ? PassPieces.accent : .white.opacity(0.62))
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }
}

/// Who it is for and how the giver signs it, with what the page does about it below.
struct PassFields<Below: View>: View {
    @Binding var friend: String
    @Binding var giver: String
    let theyRead: String
    @ViewBuilder let below: Below
    @FocusState private var isNaming: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            field(PassStrings.name, $friend).focused($isNaming)
            PassHint(text: PassStrings.onlyYou)
            field(PassStrings.yourName, $giver).padding(.top, 14)
            PassHint(text: theyRead)
            below
        }
        .onAppear { isNaming = true }
    }

    private func field(_ name: String, _ text: Binding<String>) -> some View {
        TextField("", text: text)
            .textFieldStyle(.plain)
            .foregroundStyle(.white)
            .accessibilityLabel(name)
            .background(alignment: .leading) {
                if text.wrappedValue.isEmpty {
                    Text(name).foregroundStyle(.white.opacity(0.45)).accessibilityHidden(true)
                }
            }
            .font(.system(size: 15, weight: .regular, design: .rounded))
            .padding(.horizontal, 14)
            .frame(height: 42)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.08)))
    }
}

/// A small line under a field or a button.
struct PassHint: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .regular, design: .rounded))
            .foregroundStyle(.white.opacity(0.6))
            .fixedSize(horizontal: false, vertical: true)
    }
}
#endif
