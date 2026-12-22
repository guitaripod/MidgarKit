#if os(tvOS)
import MidgarBoard
import MidgarUI
import SwiftUI

/// Two columns: what the page is about, and what there is to choose. The remote goes from one to the other with one press to the side.
struct BoardTVColumns<Aside: View, Choices: View>: View {
    let theme: MidgarTheme
    @ViewBuilder let aside: Aside
    @ViewBuilder let choices: Choices

    var body: some View {
        HStack(alignment: .center, spacing: 70) {
            VStack(alignment: .leading, spacing: 20) {
                aside
            }
            .frame(width: 710, alignment: .leading)
            .focusSection()
            BoardTVScroll(edge: 30) {
                VStack(alignment: .leading, spacing: 18) {
                    choices
                }
            }
            .focusSection()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.background.color.ignoresSafeArea())
    }
}

/// A column that scrolls when it is taller than the screen and stands in the middle when it is not. The edges leave room for what grows under the remote.
struct BoardTVScroll<Content: View>: View {
    let edge: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { room in
            ScrollView(.vertical, showsIndicators: false) {
                content
                    .padding(.horizontal, edge)
                    .padding(.vertical, 60)
                    .frame(maxWidth: .infinity, minHeight: room.size.height, alignment: .leading)
            }
        }
    }
}

extension View {
    /// Puts the remote here when the page opens, and nowhere when the person comes back to it: they find it where they left.
    func startsHere(_ isFirst: Bool = true) -> some View {
        modifier(BoardTVStart(isFirst: isFirst))
    }
}

private struct BoardTVStart: ViewModifier {
    let isFirst: Bool
    @FocusState private var isHere: Bool
    @State private var hasStarted = false

    func body(content: Content) -> some View {
        content
            .focused($isHere)
            .task(id: isFirst) {
                guard isFirst, !hasStarted else {
                    return
                }
                hasStarted = true
                await start()
            }
    }

    /// Asks for the remote until it is here or belongs elsewhere. A page that is still coming in does not get it at once.
    private func start() async {
        for _ in 0..<20 {
            isHere = true
            try? await Task.sleep(for: .milliseconds(50))
            if isHere || Task.isCancelled {
                return
            }
        }
    }
}

/// The leaf and the ladybug. Decorative, so a screen reader passes them by.
struct BoardTVMeadow: UIViewRepresentable {
    static let height: CGFloat = 300

    func makeUIView(context: Context) -> BoardMeadowView {
        BoardMeadowView(height: Self.height)
    }

    func updateUIView(_ view: BoardMeadowView, context: Context) {}
}

/// The ladybug alone, for the helper's name and a report that arrived.
struct BoardTVLadybug: UIViewRepresentable {
    let side: CGFloat

    func makeUIView(context: Context) -> BoardLadybugView {
        BoardLadybugView(side: side)
    }

    func updateUIView(_ view: BoardLadybugView, context: Context) {}
}

/// A button in the theme's type. It lifts onto a light plate while the remote is on it.
struct BoardTVButtonStyle: ButtonStyle {
    enum Kind {
        /// The one thing to do here.
        case main
        /// An equal or lesser choice.
        case quiet
        /// A few words that do something, without a ground until the remote is on them.
        case plain
    }

    let theme: MidgarTheme
    var kind = Kind.quiet

    func makeBody(configuration: Configuration) -> some View {
        BoardTVPlate(theme: theme, kind: kind, isPressed: configuration.isPressed) { configuration.label }
    }
}

private struct BoardTVPlate<Label: View>: View {
    let theme: MidgarTheme
    let kind: BoardTVButtonStyle.Kind
    let isPressed: Bool
    @ViewBuilder let label: Label
    @Environment(\.isFocused) private var isFocused
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var isStill
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        label
            .foregroundStyle(ink)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, kind == .plain ? 20 : 30)
            .padding(.vertical, kind == .plain ? 10 : 20)
            .frame(maxWidth: kind == .plain ? nil : .infinity, alignment: .leading)
            .background(shape.fill(ground))
            .overlay(shape.strokeBorder(theme.secondaryLabel.color, lineWidth: contrast == .increased && !isFocused ? 2 : 0))
            .scaleEffect(isFocused && !isStill ? (isPressed ? 1 : 1.03) : 1)
            .shadow(color: .black.opacity(isFocused ? 0.3 : 0), radius: 18, y: 10)
            .opacity(isEnabled ? 1 : 0.5)
            .animation(isStill ? nil : .easeOut(duration: 0.18), value: isFocused)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
    }

    private var ground: Color {
        switch kind {
        case _ where isFocused: .white
        case .main: theme.accent.color
        case .quiet: theme.surface.color
        case .plain: .clear
        }
    }

    private var ink: Color {
        switch kind {
        case _ where isFocused: .black
        case .main: theme.accent.ink.color
        case .quiet: theme.label.color
        case .plain: theme.accentWords.color
        }
    }
}

/// Words the remote can stop at, so that a long conversation scrolls as it is read.
struct BoardTVReadable<Content: View>: View {
    let theme: MidgarTheme
    @ViewBuilder let content: Content
    @FocusState private var isFocused: Bool

    var body: some View {
        content
            .focusable()
            .focused($isFocused)
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(theme.label.color.opacity(isFocused ? 0.55 : 0), lineWidth: 4))
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

/// The field to write in. It opens the keyboard of the Apple TV, which also takes dictation and the keyboard of an iPhone nearby.
struct BoardTVField: View {
    let theme: MidgarTheme
    let prompt: String
    @Binding var text: String
    let onSend: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField(prompt, text: $text)
                .font(theme.font(.callout))
                .focused($isFocused)
                .background(Capsule().fill(theme.surface.color.opacity(isFocused ? 0 : 1)))
                .submitLabel(.send)
                .onSubmit(sendIfWritten)
                .onChange(of: text) { words in
                    if words.unicodeScalars.count > MidgarBoardModel.maximumCharacters {
                        text = String(String.UnicodeScalarView(words.unicodeScalars.prefix(MidgarBoardModel.maximumCharacters)))
                    }
                }
            Text(BoardStrings.dictateNote)
                .font(theme.font(.caption))
                .foregroundStyle(theme.secondaryLabel.color)
                .padding(.horizontal, 20)
        }
    }

    private func sendIfWritten() {
        if !text.allSatisfy(\.isWhitespace) {
            onSend()
        }
    }
}
#endif
