#if os(iOS) || os(visionOS)
import MidgarBoard
import MidgarCore
import MidgarUI
import UIKit

/// What a row of a conversation can ask of its page.
@MainActor
protocol BoardRowDelegate: AnyObject {
    /// Whether a row may lead out of the app, to a web page or the App Store.
    var rowsLeadOut: Bool { get }
    func rowOpens(_ picture: MidgarBoardPicture, among pictures: [MidgarBoardPicture])
    func rowThumbnail(of picture: MidgarBoardPicture) async -> UIImage?
    func rowRetries(_ letter: UUID)
    func rowStartsOver(_ letter: UUID)
    func rowWithdraws(_ letter: UUID)
    func rowOpens(_ url: URL)
    func rowAnswers(_ choice: String)
    func rowLetsHelper(_ isOn: Bool)
    func rowSettles(_ outcome: MidgarBoardOutcome)
    /// Begins an answer to a message.
    func rowReplies(to seq: Int)
    /// Goes to the message another one answers.
    func rowShows(_ seq: Int)
    /// Whether messages take a heart or another reaction; a children's board has words only.
    var rowsTakeReactions: Bool { get }
    func rowReacts(_ reaction: MidgarBoardReaction?, to seq: Int)
    /// A row the person changed may need more room than it had.
    func rowGrew(_ row: UIView)
}

/// One message: the person's on the trailing side in the app's accent, everyone else's on the leading side. What most messages do without is made only for those that need it, since a long conversation makes many of these while the person scrolls.
final class BoardBubbleView: UIView {
    private let theme: MidgarTheme
    private let id: MidgarBoardRow.ID
    private weak var delegate: (any BoardRowDelegate)?
    private let column = UIStackView.board(.vertical, spacing: 4)
    private let bubble = UIView()
    private let words = BoardWords()
    private lazy var speaker = UIStackView.board(.horizontal, spacing: 5, alignment: .center)
    private lazy var face = BoardLadybugView(side: 18)
    private lazy var name = makeNote()
    private lazy var pictures = UIStackView.board(.vertical, spacing: 6)
    private lazy var quote = makeQuote()
    private lazy var badge = makeBadge()
    private lazy var wordsTop = words.topAnchor.constraint(equalTo: bubble.topAnchor, constant: 10)
    private lazy var wordsUnderQuote = words.topAnchor.constraint(equalTo: quote.bottomAnchor, constant: 6)
    private lazy var foot = makeNote()
    private lazy var buttons = UIStackView.board(.vertical, spacing: 4, alignment: .trailing)
    private var leading: NSLayoutConstraint?
    private var trailing: NSLayoutConstraint?
    private var widest: NSLayoutConstraint?
    private var shownPictures: [MidgarBoardPicture] = []
    private var repaired: MidgarBoardRefusal?
    private var content: (bubble: MidgarBoardBubble, place: BoardPlace)?
    private var showsOriginal = false

    init(id: MidgarBoardRow.ID, theme: MidgarTheme, delegate: any BoardRowDelegate) {
        self.id = id
        self.theme = theme
        self.delegate = delegate
        super.init(frame: .zero)
        build()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show(_ bubble: MidgarBoardBubble, at place: BoardPlace) {
        guard content?.bubble != bubble || content?.place != place else {
            return
        }
        let isReworded = content.map { $0.bubble.translation != bubble.translation } ?? false
        content = (bubble, place)
        isReworded ? reword() : refresh()
    }

    /// Lets other words fade into the place of those that were there.
    private func reword() {
        BoardMotion.exchange(in: self) { refresh() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let isWide = traitCollection.isAccessibilitySize
        widest?.constant = isWide ? 0 : -min(72, bounds.width * 0.16)
        self.bubble.layer.borderWidth = traitCollection.accessibilityContrast == .high ? 1 : 0
        self.bubble.layer.borderColor = theme.uiSecondaryLabel.resolvedColor(with: traitCollection).cgColor
    }

    private var isMine: Bool {
        content?.bubble.author == .person
    }

    private func build() {
        bubble.layer.cornerRadius = theme.radius.card
        bubble.layer.cornerCurve = .continuous
        words.translatesAutoresizingMaskIntoConstraints = false
        bubble.addSubview(words)
        NSLayoutConstraint.activate([
            wordsTop,
            words.leadingAnchor.constraint(equalTo: bubble.leadingAnchor, constant: 14),
            words.trailingAnchor.constraint(equalTo: bubble.trailingAnchor, constant: -14),
            words.bottomAnchor.constraint(equalTo: bubble.bottomAnchor, constant: -10)
        ])
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        let leading = column.leadingAnchor.constraint(equalTo: leadingAnchor)
        let trailing = column.trailingAnchor.constraint(equalTo: trailingAnchor)
        let widest = column.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
            column.widthAnchor.constraint(lessThanOrEqualToConstant: 480),
            widest
        ])
        (self.leading, self.trailing, self.widest) = (leading, trailing, widest)
        words.onOpen = { [weak self] in self?.delegate?.rowOpens($0) }
        bubble.addInteraction(UIContextMenuInteraction(delegate: self))
    }

    /// A small line over or under the words. What it says is read aloud with them.
    private func makeNote() -> UILabel {
        let note = UILabel.board("", .caption, theme.uiSecondaryLabel, theme: theme)
        note.isAccessibilityElement = false
        return note
    }

    private func makeQuote() -> BoardQuoteView {
        let quote = BoardQuoteView(theme: theme, lines: 2)
        quote.translatesAutoresizingMaskIntoConstraints = false
        quote.addAction(UIAction { [weak self] _ in
            guard let self, let seq = content?.bubble.quote?.seq else { return }
            delegate?.rowShows(seq)
        }, for: .touchUpInside)
        return quote
    }

    private func makeBadge() -> BoardReactionBadge {
        let badge = BoardReactionBadge(theme: theme)
        badge.onTap = { [weak self] in self?.react(nil) }
        return badge
    }

    private func refresh() {
        guard let (message, place) = content else {
            return
        }
        leading?.isActive = !isMine
        trailing?.isActive = isMine
        column.alignment = isMine ? .trailing : .leading
        let markup = BoardVoice.markup(message, showingOriginal: showsOriginal, leadsOut: delegate?.rowsLeadOut == true)
        let hasBubble = !markup.words.isEmpty || message.quote != nil
        var parts: [UIView] = []
        if !isMine, place.isFirst {
            showSpeaker(message.author)
            parts.append(speaker)
        }
        if !message.pictures.isEmpty {
            showPictures(of: message)
            parts.append(pictures)
        }
        if hasBubble {
            showWords(markup)
            showQuote(message.quote)
            parts.append(bubble)
        }
        if let reaction = message.mine ?? message.his, let above = parts.last {
            parts.append(badge)
            badge.show(reaction, isMine: message.mine != nil)
            column.setCustomSpacing(-BoardReactionBadge.overlap, after: above)
        } else if let last = column.arrangedSubviews.last(where: { $0 === bubble || $0 === pictures }) {
            column.setCustomSpacing(UIStackView.spacingUseDefault, after: last)
        }
        if place.isLast || message.delivery != .sent || message.translation != nil || message.isEdited || message.isRead {
            showFoot(message)
            parts.append(foot)
        }
        if case .refused(let refusal) = message.delivery, case .written(let letter) = id {
            showButtons(refusal, letter: letter)
            parts.append(buttons)
        }
        let isFocusLost = column.arrangedSubviews.contains { !parts.contains($0) && BoardFocus.rests(in: $0) }
        column.hold(parts)
        let speaker = markup.words.isEmpty ? parts.first { $0 === foot } : words
        describe(message, at: speaker)
        if isFocusLost {
            BoardFocus.move(to: speaker ?? self)
        }
    }

    private func showSpeaker(_ author: MidgarBoardAuthor) {
        name.text = BoardVoice.name(author)
        speaker.hold(author == .helper ? [face, name] : [name])
    }

    private func showWords(_ markup: BoardMarkup) {
        let ink = isMine ? theme.accent.ink.uiColor : theme.uiLabel
        bubble.backgroundColor = isMine ? theme.uiAccent : theme.uiSurface
        words.show(markup, font: { [theme] in theme.uiFont(.body) }, color: ink, link: isMine ? ink : theme.accentWords.uiColor)
    }

    private func showQuote(_ quoted: MidgarBoardQuote?) {
        guard let quoted else {
            if wordsUnderQuote.isActive {
                wordsUnderQuote.isActive = false
                wordsTop.isActive = true
                quote.removeFromSuperview()
            }
            return
        }
        if quote.superview == nil {
            bubble.addSubview(quote)
            wordsTop.isActive = false
            NSLayoutConstraint.activate([
                quote.topAnchor.constraint(equalTo: bubble.topAnchor, constant: 10),
                quote.leadingAnchor.constraint(equalTo: bubble.leadingAnchor, constant: 12),
                quote.trailingAnchor.constraint(equalTo: bubble.trailingAnchor, constant: -14),
                wordsUnderQuote
            ])
        }
        quote.show(quoted, ink: isMine ? theme.accent.ink.uiColor : nil)
    }

    private func showFoot(_ message: MidgarBoardBubble) {
        foot.text = BoardVoice.foot(message, showingOriginal: showsOriginal)
        foot.textAlignment = isMine ? trailingAlignment : .natural
        foot.textColor = message.isRefused ? theme.uiDestructive : theme.uiSecondaryLabel
    }

    private var trailingAlignment: NSTextAlignment {
        effectiveUserInterfaceLayoutDirection == .rightToLeft ? .left : .right
    }
}

// MARK: - Answering and reacting

extension BoardBubbleView {
    /// Whether the message is on the board, so that another one can answer it.
    var takesReply: Bool {
        content?.bubble.seq != nil
    }

    /// Whether the person can put something on it: on what others wrote, not on their own words.
    var takesReactions: Bool {
        !isMine && takesReply && delegate?.rowsTakeReactions == true
    }

    /// Moves the message aside under a finger; its row stays where it is.
    func pull(by distance: CGFloat) {
        column.transform = CGAffineTransform(translationX: distance, y: 0)
    }

    func reply() {
        content?.bubble.seq.map { delegate?.rowReplies(to: $0) }
    }

    /// A heart, or none where there was one.
    func heart() {
        react(content?.bubble.mine == .heart ? nil : .heart)
    }

    func react(_ reaction: MidgarBoardReaction?) {
        guard takesReactions, let seq = content?.bubble.seq else {
            return
        }
        delegate?.rowReacts(reaction, to: seq)
    }

    /// Shows for a moment that this is the message the person went to.
    func glow() {
        let target = content?.bubble.text.isEmpty == true && content?.bubble.quote == nil ? pictures : bubble
        let glow = CABasicAnimation(keyPath: "opacity")
        glow.preferredFrameRateRange = MidgarFrameRate.motion.range()
        (glow.fromValue, glow.toValue, glow.duration, glow.autoreverses, glow.repeatCount) = (1, 0.45, 0.22, true, 2)
        target.layer.add(glow, forKey: "glow")
    }
}

// MARK: - Pictures and buttons

private extension BoardBubbleView {
    func showPictures(of message: MidgarBoardBubble) {
        let shown = message.pictures
        guard shown.map(\.id) != shownPictures.map(\.id) else {
            return
        }
        shownPictures = shown
        pictures.removeAll()
        pictures.alignment = isMine ? .trailing : .leading
        for start in stride(from: 0, to: shown.count, by: 2) {
            let pair = shown[start..<min(start + 2, shown.count)]
            let row = UIStackView.board(.horizontal, spacing: 6)
            for (offset, picture) in pair.enumerated() {
                row.addArrangedSubview(tile(picture, named: BoardVoice.picture(start + offset + 1, of: message), among: shown))
            }
            pictures.addArrangedSubview(row)
        }
    }

    func tile(_ picture: MidgarBoardPicture, named name: String, among all: [MidgarBoardPicture]) -> UIView {
        let isAlone = all.count == 1
        let button = UIButton(type: .custom)
        button.backgroundColor = theme.uiSecondaryLabel.withAlphaComponent(0.15)
        button.layer.cornerRadius = theme.radius.medium
        button.layer.cornerCurve = .continuous
        button.clipsToBounds = true
        button.imageView?.contentMode = .scaleAspectFill
        button.accessibilityLabel = name
        button.accessibilityTraits = [.image, .button]
        button.accessibilityIgnoresInvertColors = true
        button.addAction(UIAction { [weak self] _ in self?.delegate?.rowOpens(picture, among: all) }, for: .primaryActionTriggered)
        let ratio = CGFloat(max(1, picture.width)) / CGFloat(max(1, picture.height))
        let height: CGFloat = isAlone ? 200 : 132
        button.heightAnchor.constraint(equalToConstant: height).isActive = true
        button.widthAnchor.constraint(equalToConstant: min(isAlone ? 230 : 112, max(84, height * ratio))).isActive = true
        Task { [weak self, weak button] in
            let image = await self?.delegate?.rowThumbnail(of: picture)
            guard let button else { return }
            BoardMotion.exchange(in: button) { button.setImage(image, for: .normal) }
        }
        return button
    }

    /// What the person can do about a message the board would not take. The buttons stay as long as the reason does, so that a screen reader can rest on them.
    func showButtons(_ refusal: MidgarBoardRefusal, letter: UUID) {
        guard refusal != repaired else {
            return
        }
        repaired = refusal
        buttons.removeAll()
        switch refusal {
        case .gone, .full: addButton(BoardStrings.startNewConversation, .plain) { $0.rowStartsOver(letter) }
        case .unacceptable, .nameless: addButton(BoardStrings.tryAgain, .plain) { $0.rowRetries(letter) }
        case .blocked: break
        }
        addButton(BoardStrings.delete, .destructive) { $0.rowWithdraws(letter) }
    }

    /// A button under the person's own words, on their side of the page.
    private func addButton(_ words: String, _ kind: BoardButton.Kind, action: @escaping @MainActor (any BoardRowDelegate) -> Void) {
        let button = BoardButton(words, kind: kind, theme: theme) { [weak self] in self?.delegate.map(action) }
        button.lines = .trailing
        buttons.addArrangedSubview(button)
    }
}

// MARK: - Reading aloud, copying and translating

extension BoardBubbleView: UIContextMenuInteractionDelegate {
    /// Gives everything about the message to one of its parts to read aloud.
    private func describe(_ message: MidgarBoardBubble, at speaker: UIView?) {
        words.isAccessibilityElement = speaker === words
        guard let speaker else {
            return
        }
        speaker.isAccessibilityElement = true
        speaker.accessibilityLabel = BoardVoice.spoken(message, showingOriginal: showsOriginal)
        speaker.accessibilityTraits = .staticText
        speaker.accessibilityCustomActions = spokenActions(message)
    }

    private func spokenActions(_ message: MidgarBoardBubble) -> [UIAccessibilityCustomAction] {
        var actions: [UIAccessibilityCustomAction] = []
        if takesReply {
            actions.append(UIAccessibilityCustomAction(name: BoardStrings.reply) { [weak self] _ in
                self?.reply()
                return true
            })
        }
        if takesReactions {
            actions += MidgarBoardReaction.allCases.filter { $0 != message.mine }.map { reaction in
                UIAccessibilityCustomAction(name: "\(BoardStrings.react) \(reaction.emoji)") { [weak self] _ in
                    self?.react(reaction)
                    return true
                }
            }
            if message.mine != nil {
                actions.append(UIAccessibilityCustomAction(name: BoardStrings.removeReaction) { [weak self] _ in
                    self?.react(nil)
                    return true
                })
            }
        }
        actions.append(UIAccessibilityCustomAction(name: BoardStrings.copy) { [weak self] _ in
            self?.copyWords()
            return true
        })
        if message.translation != nil {
            actions.append(UIAccessibilityCustomAction(name: showsOriginal ? BoardStrings.showTranslation : BoardStrings.showOriginal) { [weak self] _ in
                self?.flip()
                return true
            })
        }
        actions += words.links.map { link in
            UIAccessibilityCustomAction(name: link.absoluteString) { [weak self] _ in
                self?.delegate?.rowOpens(link)
                return true
            }
        }
        return actions
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        guard let message = content?.bubble, !message.text.isEmpty || takesReply else {
            return nil
        }
        let showsOriginal = showsOriginal
        return UIContextMenuConfiguration(actionProvider: { [weak self] _ in
            var items: [UIMenuElement] = []
            if self?.takesReactions == true {
                items.append(Self.palette(chosen: message.mine) { self?.react($0) })
            }
            if self?.takesReply == true {
                items.append(UIAction(title: BoardStrings.reply, image: UIImage(systemName: "arrowshape.turn.up.left")) { _ in self?.reply() })
            }
            if !message.text.isEmpty {
                items.append(UIAction(title: BoardStrings.copy, image: UIImage(systemName: "doc.on.doc")) { _ in self?.copyWords() })
            }
            if message.translation != nil {
                items.append(UIAction(title: showsOriginal ? BoardStrings.showTranslation : BoardStrings.showOriginal, image: UIImage(systemName: "globe")) { _ in self?.flip() })
            }
            return UIMenu(children: items)
        })
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configuration: UIContextMenuConfiguration, highlightPreviewForItemWithIdentifier identifier: any NSCopying) -> UITargetedPreview? {
        .board(bubble, corner: theme.radius.card)
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configuration: UIContextMenuConfiguration, dismissalPreviewForItemWithIdentifier identifier: any NSCopying) -> UITargetedPreview? {
        .board(bubble, corner: theme.radius.card)
    }

    /// The reactions side by side; the one that is on the message takes itself off.
    private static func palette(chosen: MidgarBoardReaction?, _ choose: @escaping @MainActor (MidgarBoardReaction?) -> Void) -> UIMenu {
        let actions = MidgarBoardReaction.allCases.map { reaction in
            UIAction(title: reaction.emoji, image: reaction.picture, state: reaction == chosen ? .on : .off) { _ in choose(reaction == chosen ? nil : reaction) }
        }
        guard #available(iOS 17, *) else {
            let menu = UIMenu(options: .displayInline, children: actions)
            menu.preferredElementSize = .small
            return menu
        }
        return UIMenu(options: [.displayInline, .displayAsPalette], children: actions)
    }

    private func copyWords() {
        guard let message = content?.bubble else {
            return
        }
        UIPasteboard.general.string = BoardVoice.markup(message, showingOriginal: showsOriginal, leadsOut: false).words
    }

    private func flip() {
        showsOriginal.toggle()
        reword()
        delegate?.rowGrew(self)
        BoardFocus.move(to: words)
    }
}

/// A message's words, which begin at the side their own language begins at. They are a plain label, and a text view only once there is a link in them, since a text view costs many times as much.
final class BoardWords: UIView {
    /// What the words were drawn from, to draw them again in another size.
    private struct Look {
        let markup: BoardMarkup
        let font: () -> UIFont
        let color: UIColor
        let link: UIColor
    }

    var onOpen: ((URL) -> Void)?
    private let label = UILabel()
    private var linked: UITextView?
    private var look: Look?

    var links: [URL] {
        look?.markup.links.map(\.url) ?? []
    }

    init() {
        super.init(frame: .zero)
        label.numberOfLines = 0
        label.adjustsFontForContentSizeCategory = true
        label.isAccessibilityElement = false
        fill(with: label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show(_ markup: BoardMarkup, font: @escaping () -> UIFont, color: UIColor, link: UIColor) {
        look = Look(markup: markup, font: font, color: color, link: link)
        draw()
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if previous?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory, look.map({ !$0.markup.runs.isEmpty || !$0.markup.links.isEmpty }) == true {
            draw()
        }
    }

    private func draw() {
        guard let look else {
            return
        }
        let markup = look.markup
        let alignment = Self.alignment(of: markup.words)
        label.isHidden = !markup.links.isEmpty
        if markup.runs.isEmpty {
            label.text = markup.words
            label.font = look.font()
            label.textColor = markup.links.isEmpty ? look.color : .clear
        } else {
            label.attributedText = markup.attributed(font: look.font(), color: markup.links.isEmpty ? look.color : .clear)
        }
        label.textAlignment = alignment
        guard !markup.links.isEmpty else {
            linked?.removeFromSuperview()
            linked = nil
            return
        }
        let view = linked ?? makeLinked()
        view.linkTextAttributes = [.foregroundColor: look.link, .underlineStyle: NSUnderlineStyle.single.rawValue]
        view.attributedText = markup.attributed(font: look.font(), color: look.color)
        view.textAlignment = alignment
    }

    private static func alignment(of text: String) -> NSTextAlignment {
        switch BoardDirection(of: text) {
        case .leftToRight: .left
        case .rightToLeft: .right
        case nil: .natural
        }
    }

    private func makeLinked() -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.isAccessibilityElement = false
        view.delegate = self
        fill(with: view)
        linked = view
        return view
    }
}

extension BoardWords: UITextViewDelegate {
    func textView(_ textView: UITextView, shouldInteractWith url: URL, in characterRange: NSRange, interaction: UITextItemInteraction) -> Bool {
        guard interaction == .invokeDefaultAction else {
            return true
        }
        onOpen?(url)
        return false
    }
}
#endif
