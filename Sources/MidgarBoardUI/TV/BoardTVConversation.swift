#if os(tvOS)
import MidgarBoard
import MidgarUI
import SwiftUI

/// A conversation on Apple TV: what was said on one side, and on the other what the person can do next, always in reach.
struct BoardTVConversation: View {
    @ObservedObject var route: BoardTVRoute
    let theme: MidgarTheme
    let id: UUID
    @State private var text = ""
    @State private var asksToDelete = false
    @State private var isSettling = false
    @State private var didNotGetThrough = false
    /// For a moment after the page opened, the remote goes to what is asked there. Later nothing that comes in takes it out of the person's hands.
    @State private var isOpening = true

    private var model: MidgarBoardModel {
        route.model
    }

    var body: some View {
        content
            .background(theme.background.color.ignoresSafeArea())
            .onAppear {
                text = model.draft(in: id).text
                model.follow(id)
            }
            .onDisappear { model.unfollow(id) }
            .onChange(of: text) { model.keep(MidgarBoardDraft(text: $0), in: id) }
            .alert(BoardStrings.deleteQuestion, isPresented: $asksToDelete) {
                Button(BoardStrings.delete, role: .destructive) { model.delete(id) }
                Button(BoardStrings.cancel, role: .cancel) {}
            } message: {
                Text(BoardStrings.deleteConsequence)
            }
            .alert(BoardStrings.didNotGetThrough, isPresented: $didNotGetThrough) {
                Button(BoardStrings.okay, role: .cancel) {}
            }
    }

    @ViewBuilder private var content: some View {
        if let conversation = model.conversation(id) {
            HStack(alignment: .center, spacing: 70) {
                BoardTVMessages(items: BoardItem.items(for: conversation.rows), theme: theme, isLoading: !conversation.isComplete && model.readingTrouble(of: id) == nil) { [model, id] picture in
                    await model.picture(picture.id, in: id)
                }
                .focusSection()
                BoardTVScroll(edge: 24) {
                    VStack(alignment: .leading, spacing: 18) {
                        answers(conversation)
                        others(conversation)
                    }
                }
                .frame(width: 640)
                .focusSection()
            }
            .task(id: conversation.isComplete) {
                guard conversation.isComplete else {
                    return
                }
                try? await Task.sleep(for: .seconds(3))
                isOpening = Task.isCancelled && isOpening
            }
        } else {
            Color.clear
                .onAppear { route.leave(id) }
        }
    }

    // MARK: What to do next

    @ViewBuilder private func answers(_ conversation: MidgarBoardConversation) -> some View {
        if model.readingTrouble(of: id) != nil, !conversation.isComplete {
            Text(BoardStrings.cannotRead)
                .font(theme.font(.callout))
                .foregroundStyle(theme.secondaryLabel.color)
            choice(BoardStrings.tryAgain) {
                model.unfollow(id)
                model.follow(id)
            }
        }
        ForEach(conversation.rows) { row in
            switch row.content {
            case .consent: consent
            case .choices(let choices): ForEach(choices, id: \.self) { words in choice(words) { answer(words) }.startsHere(isOpening && words == choices.first) }
            case .verdict: verdict
            case .notice(let notice, _): update(notice)
            case .bubble(let bubble): repairs(bubble, row: row.id)
            case .writing, .marcusWriting, .unseen: EmptyView()
            }
        }
        if !model.isBlocked, !conversation.isClosedToWords {
            BoardTVField(theme: theme, prompt: BoardVoice.prompt(in: conversation), text: $text, onSend: send)
                .startsHere(isOpening && conversation.isComplete && !conversation.rows.contains(where: \.asksSomething))
                .padding(.top, 10)
            if !text.allSatisfy(\.isWhitespace) {
                choice(BoardStrings.send, kind: .main, act: send)
            }
        }
    }

    private var consent: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(BoardStrings.wantAnAnswer)
                .font(theme.font(.headline))
                .accessibilityAddTraits(.isHeader)
            Text(BoardStrings.helperOffer)
                .font(theme.font(.caption))
            Text(BoardStrings.helperAge)
                .font(theme.font(.caption))
                .foregroundStyle(theme.secondaryLabel.color)
            choice(BoardStrings.helperYes, kind: .main) { model.setHelper(true, in: id) }
                .startsHere(isOpening)
                .padding(.top, 8)
            choice(BoardStrings.helperNo) { model.setHelper(false, in: id) }
        }
        .foregroundStyle(theme.label.color)
        .padding(.bottom, 20)
    }

    private var verdict: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(BoardStrings.isItGone)
                .font(theme.font(.headline))
                .foregroundStyle(theme.label.color)
                .accessibilityAddTraits(.isHeader)
            choice(BoardStrings.itIsGone, symbol: "checkmark", kind: .main) { settle(.gone) }
                .startsHere(isOpening)
            choice(BoardStrings.stillHappening) { settle(.still) }
        }
        .disabled(isSettling)
        .padding(.bottom, 20)
    }

    @ViewBuilder private func update(_ notice: MidgarBoardNotice) -> some View {
        if model.leadsOut, let page = BoardVoice.update(notice) {
            choice(BoardStrings.update, symbol: "arrow.down.app.fill", kind: .main) { UIApplication.shared.open(page) }
        }
    }

    /// What the person can do about a message the board would not take.
    @ViewBuilder private func repairs(_ bubble: MidgarBoardBubble, row: MidgarBoardRow.ID) -> some View {
        if case .refused(let refusal) = bubble.delivery, case .written(let letter) = row {
            switch refusal {
            case .gone, .full: choice(BoardStrings.startNewConversation) { model.startOver(with: letter).map(route.show) }
            case .unacceptable, .nameless: choice(BoardStrings.tryAgain) { model.retry(letter) }
            case .blocked: EmptyView()
            }
            choice(BoardStrings.delete) { model.withdraw(letter) }
        }
    }

    // MARK: Everything else

    @ViewBuilder private func others(_ conversation: MidgarBoardConversation) -> some View {
        Group {
            if let context = conversation.context, !BoardVoice.facts(context).isEmpty {
                other(BoardStrings.whatWentAlong, symbol: "info.circle") { route.places.append(.facts(.sent(context))) }
                    .padding(.top, 40)
            }
            if model.offersHelper, model.helper != .unasked {
                let isOn = model.helper == .on
                other(BoardStrings.letHelperAnswer, symbol: isOn ? "checkmark.circle.fill" : "circle") { model.setHelper(!isOn, in: id) }
                    .accessibilityAddTraits(isOn ? [.isSelected] : [])
            }
            other(BoardStrings.deleteConversation, symbol: "trash") { asksToDelete = true }
        }
    }

    private func choice(_ title: String, symbol: String? = nil, kind: BoardTVButtonStyle.Kind = .quiet, act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 16) {
                symbol.map { Image(systemName: $0) }
                Text(title)
            }
            .font(theme.font(.callout))
        }
        .buttonStyle(BoardTVButtonStyle(theme: theme, kind: kind))
    }

    private func other(_ title: String, symbol: String, act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Label(title, systemImage: symbol)
                .font(theme.font(.caption))
        }
        .buttonStyle(BoardTVButtonStyle(theme: theme, kind: .plain))
    }

    // MARK: Doing it

    private func send() {
        guard model.send(MidgarBoardDraft(text: text), in: id, through: .answer) != nil else {
            return
        }
        text = ""
    }

    /// Sends an answer of one press. What the person had begun to write stays in the field.
    private func answer(_ words: String) {
        model.send(MidgarBoardDraft(text: words), in: id, through: .answer)
        model.keep(MidgarBoardDraft(text: text), in: id)
    }

    private func settle(_ outcome: MidgarBoardOutcome) {
        isSettling = true
        Task {
            didNotGetThrough = await !model.settle(id, outcome)
            isSettling = false
        }
    }
}

private extension MidgarBoardRow {
    /// Whether the person is asked something they answer with one press.
    var asksSomething: Bool {
        switch content {
        case .consent, .choices, .verdict: true
        case .bubble, .notice, .writing, .marcusWriting, .unseen: false
        }
    }
}

/// What was said, from top to bottom. It opens at its end and goes there again whenever something new comes.
private struct BoardTVMessages: View {
    let items: [BoardItem]
    let theme: MidgarTheme
    let isLoading: Bool
    let load: (MidgarBoardPicture) async -> Data?
    @State private var known: [BoardItem] = []
    @State private var hasOpened = false
    @Environment(\.accessibilityReduceMotion) private var isStill

    private var said: [BoardItem] {
        items.filter { item in
            switch item.content {
            case .day, .bubble, .notice, .writing, .marcusWriting, .unseen: true
            case .consent, .choices, .verdict: false
            }
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            BoardTVScroll(edge: 24) {
                VStack(spacing: 0) {
                    if isLoading, said.isEmpty {
                        ProgressView()
                    }
                    ForEach(said) { item in
                        row(item)
                            .padding(.top, points(item.gap))
                            .id(item.id)
                    }
                }
            }
            .onAppear { known = items }
            .onChange(of: items, perform: tell)
            .task(id: items) { await goToEnd(proxy) }
        }
    }

    /// Goes to the end once the newest row has found its place, at once the first time and gliding from then on.
    private func goToEnd(_ proxy: ScrollViewProxy) async {
        try? await Task.sleep(for: .milliseconds(60))
        guard !Task.isCancelled, let last = said.last?.id else {
            return
        }
        withAnimation(hasOpened && !isStill ? .easeOut(duration: 0.3) : nil) { proxy.scrollTo(last, anchor: .bottom) }
        hasOpened = !isLoading
    }

    /// Has a screen reader read out what just came. What was there when the conversation opened is not news.
    private func tell(_ new: [BoardItem]) {
        let news = BoardItem.news(in: new, since: known)
        known = new
        if hasOpened, !news.isEmpty {
            UIAccessibility.post(notification: .announcement, argument: news)
        }
    }

    private func points(_ gap: BoardItem.Gap) -> CGFloat {
        switch gap {
        case .run: 6
        case .row: 28
        case .day: 40
        }
    }

    private func busy(_ words: String) -> some View {
        Text(words)
            .font(theme.font(.caption))
            .foregroundStyle(theme.secondaryLabel.color)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func row(_ item: BoardItem) -> some View {
        switch item.content {
        case .day(let day):
            Text(day)
                .font(theme.font(.caption))
                .foregroundStyle(theme.secondaryLabel.color)
                .accessibilityAddTraits(.isHeader)
        case .bubble(let bubble, let place):
            BoardTVBubble(bubble: bubble, place: place, theme: theme, load: load)
        case .notice(let notice, let date):
            BoardTVNotice(notice: notice, date: date, theme: theme)
        case .writing:
            busy(BoardStrings.readingYourWords)
        case .marcusWriting:
            busy(BoardStrings.marcusIsWriting)
        case .unseen:
            Text(BoardStrings.newMessages)
                .font(theme.font(.caption))
                .foregroundStyle(theme.accentWords.color)
                .accessibilityAddTraits(.isHeader)
        case .consent, .choices, .verdict:
            EmptyView()
        }
    }
}

/// One message. A long one is cut into parts the remote can stop at, so that all of it can be read.
private struct BoardTVBubble: View {
    let bubble: MidgarBoardBubble
    let place: BoardPlace
    let theme: MidgarTheme
    let load: (MidgarBoardPicture) async -> Data?

    private var isMine: Bool {
        bubble.author == .person
    }

    var body: some View {
        VStack(alignment: isMine ? .trailing : .leading, spacing: 8) {
            if !isMine, place.isFirst {
                HStack(spacing: 10) {
                    if bubble.author == .helper {
                        BoardTVLadybug(side: 32).frame(width: 32, height: 32)
                    }
                    Text(BoardVoice.name(bubble.author))
                        .font(theme.font(.caption))
                        .foregroundStyle(theme.secondaryLabel.color)
                }
                .accessibilityHidden(true)
            }
            ForEach(Array(bubble.pictures.enumerated()), id: \.element.id) { index, picture in
                BoardTVPicture(picture: picture, label: BoardVoice.picture(index + 1, of: bubble), load: load)
            }
            if let quote = bubble.quote {
                Text(BoardStrings.said(BoardVoice.name(quote.author), BoardVoice.text(quote)))
                    .font(theme.font(.caption))
                    .foregroundStyle(theme.secondaryLabel.color)
                    .lineLimit(1)
                    .padding(.leading, 18)
                    .overlay(alignment: .leading) { Capsule().fill(theme.accent.color).frame(width: 5) }
                    .accessibilityLabel(BoardStrings.answers(BoardStrings.said(BoardVoice.name(quote.author), BoardVoice.text(quote))))
            }
            ForEach(Array(BoardVoice.parts(of: BoardVoice.markup(bubble, leadsOut: false).words).enumerated()), id: \.offset) { index, words in
                BoardTVReadable(theme: theme) {
                    Text(words)
                        .font(theme.font(.callout))
                        .foregroundStyle(isMine ? theme.accent.ink.color : theme.label.color)
                        .padding(.horizontal, 26)
                        .padding(.vertical, 16)
                        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(isMine ? theme.accent.color : theme.surface.color))
                }
                .accessibilityLabel(index == 0 ? BoardStrings.said(BoardVoice.name(bubble.author), words) : words)
            }
            if let reaction = bubble.his ?? bubble.mine {
                Text(reaction.emoji)
                    .font(theme.font(.callout))
                    .accessibilityLabel(bubble.his == nil ? BoardStrings.youReacted(reaction.emoji) : BoardStrings.marcusReacted(reaction.emoji))
            }
            if place.isLast || bubble.delivery != .sent || bubble.translation != nil || bubble.isEdited || bubble.isRead {
                Text(BoardVoice.foot(bubble))
                    .font(theme.font(.caption))
                    .foregroundStyle(bubble.isRefused ? theme.destructive.color : theme.secondaryLabel.color)
                    .padding(.horizontal, 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: isMine ? .trailing : .leading)
        .padding(isMine ? .leading : .trailing, 110)
    }
}

/// A picture that was sent from another device.
private struct BoardTVPicture: View {
    let picture: MidgarBoardPicture
    let label: String
    let load: (MidgarBoardPicture) async -> Data?
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.gray.opacity(0.2)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            }
        }
        .frame(width: 320 * ratio, height: 320)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isImage)
        .task {
            guard let data = await load(picture) else {
                return
            }
            image = await BoardThumbnail.make(data, points: 640, scale: 1)
        }
    }

    private var ratio: CGFloat {
        guard picture.height > 0 else {
            return 1
        }
        return min(2, max(0.4, CGFloat(picture.width) / CGFloat(picture.height)))
    }
}

/// Something the board says happened.
private struct BoardTVNotice: View {
    let notice: MidgarBoardNotice
    let date: Date
    let theme: MidgarTheme

    var body: some View {
        HStack(spacing: 14) {
            if notice == .received {
                BoardTVLadybug(side: 48).frame(width: 48, height: 48)
            } else {
                Image(systemName: BoardVoice.symbol(notice))
                    .foregroundStyle(BoardVoice.isGoodNews(notice) ? theme.success.color : theme.secondaryLabel.color)
            }
            Text(BoardVoice.text(notice))
                .foregroundStyle(theme.secondaryLabel.color)
        }
        .font(theme.font(.caption))
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(BoardVoice.text(notice)) \(BoardVoice.time(date))")
    }
}

/// Everything that goes along with a report, readable before it is sent and afterwards, and where all of it goes.
struct BoardTVFacts: View {
    @ObservedObject var route: BoardTVRoute
    let theme: MidgarTheme
    let subject: BoardFactsSubject
    let privacyPolicy: URL?

    var body: some View {
        let audience = route.model.configuration.audience
        BoardTVColumns(theme: theme) {
            Text(subject.title)
                .font(theme.font(.title2))
                .foregroundStyle(theme.label.color)
                .accessibilityAddTraits(.isHeader)
            Text(audience == .everyone ? BoardStrings.goesAlongNote : BoardStrings.comesAlongForGrownUps)
                .font(theme.font(.callout))
                .foregroundStyle(theme.secondaryLabel.color)
        } choices: {
            ForEach(subject.facts(in: route.model)) { fact in
                BoardTVReadable(theme: theme) {
                    HStack(alignment: .firstTextBaseline, spacing: 30) {
                        Text(fact.name)
                            .foregroundStyle(theme.label.color)
                        Spacer(minLength: 0)
                        Text(fact.value)
                            .foregroundStyle(theme.secondaryLabel.color)
                            .multilineTextAlignment(.trailing)
                    }
                    .font(theme.font(.callout))
                    .padding(.horizontal, 30)
                    .padding(.vertical, 18)
                    .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(theme.surface.color))
                }
                .accessibilityElement(children: .combine)
            }
            BoardTVHeading(BoardStrings.whereItGoes, theme: theme)
            BoardTVReadable(theme: theme) {
                VStack(alignment: .leading, spacing: 14) {
                    Text(BoardVoice.whereItGoes(audience, helperReads: route.model.helper == .on))
                    if let privacyPolicy, let host = privacyPolicy.host {
                        Text("\(BoardStrings.privacyPolicy): \(host)\(privacyPolicy.path)")
                    }
                }
                .font(theme.font(.caption))
                .foregroundStyle(theme.secondaryLabel.color)
                .padding(16)
            }
        }
        .task {
            if subject.isUnsent {
                await route.model.gather()
            }
        }
    }
}
#endif
