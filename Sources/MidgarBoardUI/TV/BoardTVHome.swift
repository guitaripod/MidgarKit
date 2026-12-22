#if os(tvOS)
import MidgarBoard
import MidgarCore
import MidgarUI
import SwiftUI

/// The first screen on Apple TV: the friendly question, the ways to begin as large buttons, and under them what the person wrote before and what is known already.
struct BoardTVHome: View {
    @ObservedObject var route: BoardTVRoute
    let theme: MidgarTheme
    @State private var didNotGetThrough = false

    private var model: MidgarBoardModel {
        route.model
    }

    var body: some View {
        BoardTVColumns(theme: theme) {
            aside
        } choices: {
            if model.isBlocked {
                Button(BoardStrings.okay) { route.onClose() }
                    .buttonStyle(BoardTVButtonStyle(theme: theme))
                    .font(theme.font(.callout))
                    .startsHere()
            } else {
                ForEach(MidgarBoardStarter.allCases, id: \.self, content: starter)
            }
            conversations
            known
        }
        .task { await model.refresh() }
        .alert(BoardStrings.didNotGetThrough, isPresented: $didNotGetThrough) {
            Button(BoardStrings.okay, role: .cancel) {}
        }
    }

    @ViewBuilder private var aside: some View {
        BoardTVMeadow()
            .frame(height: BoardTVMeadow.height)
        if model.isBlocked {
            Text(BoardStrings.closedHome(MidgarSupport.address))
                .font(theme.font(.callout))
                .foregroundStyle(theme.secondaryLabel.color)
        } else {
            Text(BoardVoice.title(model.configuration.wording))
                .font(theme.font(.title2))
                .foregroundStyle(theme.label.color)
                .accessibilityAddTraits(.isHeader)
            Text(BoardVoice.intro(model.configuration.audience, app: model.configuration.appName))
                .font(theme.font(.callout))
                .foregroundStyle(theme.secondaryLabel.color)
            if let trouble = model.homeTrouble {
                Text(BoardVoice.text(trouble))
                    .font(theme.font(.caption))
                    .foregroundStyle(theme.warning.color)
            }
            Text(BoardVoice.comesAlong(model.configuration.audience))
                .font(theme.font(.caption))
                .foregroundStyle(theme.secondaryLabel.color)
                .padding(.top, 12)
            Button(BoardStrings.seeWhatGoesAlong) { route.places.append(.facts(of: nil)) }
                .buttonStyle(BoardTVButtonStyle(theme: theme, kind: .plain))
                .font(theme.font(.caption))
                .padding(.leading, -20)
        }
    }

    private func starter(_ starter: MidgarBoardStarter) -> some View {
        Button { route.places.append(.writing(starter)) } label: {
            Label {
                Text(BoardVoice.title(starter))
            } icon: {
                Image(systemName: BoardVoice.symbol(starter)).frame(width: 60)
            }
            .font(theme.font(.callout))
        }
        .buttonStyle(BoardTVButtonStyle(theme: theme))
        .startsHere(starter == MidgarBoardStarter.allCases.first)
    }

    @ViewBuilder private var conversations: some View {
        let lines = BoardConversationLine.lines(of: model)
        if !lines.isEmpty {
            BoardTVHeading(BoardStrings.yourConversations, theme: theme)
            ForEach(lines) { line in
                Button { route.show(line.id) } label: { BoardTVConversationLabel(line: line, theme: theme) }
                    .buttonStyle(BoardTVButtonStyle(theme: theme))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(line.spoken)
                    .accessibilityValue(line.isUnread ? BoardStrings.unread : "")
                    .accessibilityAddTraits(.isButton)
            }
        }
    }

    @ViewBuilder private var known: some View {
        let lines = BoardKnownLine.lines(of: model)
        if !lines.isEmpty {
            BoardTVHeading(BoardStrings.alreadyKnown, note: BoardVoice.knownNote(model.configuration.audience), theme: theme)
            ForEach(lines) { line in
                BoardTVKnownRow(line: line, theme: theme) { isOn in
                    Task { didNotGetThrough = await !model.setMeToo(isOn, bug: line.id) }
                }
            }
        }
    }
}

/// A heading over a list.
struct BoardTVHeading: View {
    let title: String
    let note: String?
    let theme: MidgarTheme

    init(_ title: String, note: String? = nil, theme: MidgarTheme) {
        self.title = title
        self.note = note
        self.theme = theme
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(theme.font(.headline))
                .foregroundStyle(theme.label.color)
                .accessibilityAddTraits(.isHeader)
            if let note {
                Text(note)
                    .font(theme.font(.caption))
                    .foregroundStyle(theme.secondaryLabel.color)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 34)
    }
}

/// What a conversation began with, how it stands and what was said last.
private struct BoardTVConversationLabel: View {
    let line: BoardConversationLine
    let theme: MidgarTheme
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 22) {
            Image(systemName: line.standing.symbol)
                .foregroundStyle(line.standing.tone == .good && !isFocused ? theme.success.color : isFocused ? .black.opacity(0.6) : theme.secondaryLabel.color)
            VStack(alignment: .leading, spacing: 6) {
                Text(line.opening)
                    .font(theme.font(.callout))
                    .fontWeight(line.isUnread ? .semibold : .regular)
                    .lineLimit(2)
                Text(line.preview)
                    .font(theme.font(.caption))
                    .opacity(0.65)
                    .lineLimit(2)
            }
            Spacer(minLength: 20)
            VStack(alignment: .trailing, spacing: 10) {
                Text(line.time)
                    .font(theme.font(.caption))
                    .opacity(0.65)
                if line.isUnread {
                    Circle()
                        .fill(theme.accent.color)
                        .frame(width: 16, height: 16)
                }
            }
        }
    }
}

/// A known bug: one press says "me too" or takes it back. A fixed one only says so, like every one in a children's app.
private struct BoardTVKnownRow: View {
    let line: BoardKnownLine
    let theme: MidgarTheme
    let onMeToo: (Bool) -> Void

    var body: some View {
        Button { if line.takesMeToo { onMeToo(!line.isMine) } } label: {
            HStack(spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(line.title)
                        .font(theme.font(.callout))
                    if line.standing.text != BoardStrings.statusKnown {
                        Text(line.standing.text)
                            .font(theme.font(.caption))
                            .opacity(0.65)
                    }
                }
                Spacer(minLength: 20)
                if line.takesMeToo {
                    Label(line.people > 0 ? "\(BoardStrings.meToo) · \(line.people.formatted())" : BoardStrings.meToo, systemImage: line.isMine ? "hand.raised.fill" : "hand.raised")
                        .font(theme.font(.caption))
                }
            }
        }
        .buttonStyle(BoardTVButtonStyle(theme: theme))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.takesMeToo ? BoardStrings.meTooAbout(line.title) : BoardVoice.sentences([line.title, line.standing.text]))
        .accessibilityValue(line.takesMeToo && line.people > 0 ? line.people.formatted() : "")
        .accessibilityAddTraits(traits)
    }
}

private extension BoardTVKnownRow {
    var traits: AccessibilityTraits {
        guard line.takesMeToo else {
            return []
        }
        return line.isMine ? [.isButton, .isSelected] : .isButton
    }
}

/// Saying more about how it began, or sending it as it is.
struct BoardTVWriting: View {
    @ObservedObject var route: BoardTVRoute
    let theme: MidgarTheme
    let starter: MidgarBoardStarter
    @State private var text = ""

    var body: some View {
        BoardTVColumns(theme: theme) {
            BoardTVMeadow()
                .frame(height: BoardTVMeadow.height)
            Label(BoardVoice.title(starter), systemImage: BoardVoice.symbol(starter))
                .font(theme.font(.title2))
                .foregroundStyle(theme.label.color)
                .accessibilityAddTraits(.isHeader)
            Text(BoardVoice.comesAlong(route.model.configuration.audience))
                .font(theme.font(.caption))
                .foregroundStyle(theme.secondaryLabel.color)
        } choices: {
            BoardTVField(theme: theme, prompt: BoardVoice.prompt(starter, hasPictures: false, takesPictures: false), text: $text, onSend: send)
                .startsHere()
            Button(isEmpty ? BoardStrings.sendAsItIs : BoardStrings.send, action: send)
                .buttonStyle(BoardTVButtonStyle(theme: theme, kind: isEmpty ? .quiet : .main))
                .font(theme.font(.callout))
                .padding(.top, 20)
        }
        .onAppear {
            text = route.model.draft(in: nil).text
        }
        .onChange(of: text) { words in
            route.keep(words, starter)
        }
    }

    private var isEmpty: Bool {
        text.allSatisfy(\.isWhitespace)
    }

    private func send() {
        route.send(text, starter)
    }
}
#endif
