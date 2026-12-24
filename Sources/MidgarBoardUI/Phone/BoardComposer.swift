#if os(iOS) || os(visionOS)
import MidgarBoard
import MidgarUI
import UIKit

@MainActor
protocol BoardComposerDelegate: AnyObject {
    func composer(_ composer: BoardComposer, changed draft: MidgarBoardDraft)
    func composerSends(_ composer: BoardComposer)
    func composerWantsPictures(_ composer: BoardComposer, from source: BoardPictureSource)
    /// The person no longer answers the one message they had chosen.
    func composerDropsQuote(_ composer: BoardComposer)
    func composer(_ composer: BoardComposer, received pictures: [UIImage])
    func composer(_ composer: BoardComposer, opens picture: MidgarBoardPicture)
    func composer(_ composer: BoardComposer, removes picture: MidgarBoardPicture)
    func composer(_ composer: BoardComposer, thumbnailOf picture: MidgarBoardPicture) async -> UIImage?
    /// The person is about to write, and the keyboard comes.
    func composerWakes(_ composer: BoardComposer)
    /// The person stopped writing, and the keyboard goes.
    func composerRests(_ composer: BoardComposer)
}

/// Where a picture can come from.
enum BoardPictureSource {
    case library, files, clipboard
}

/// Where the person writes: the pictures that go along, the words, and one button to send. It is one piece of glass that grows with what is in it, up to the room its page has.
final class BoardComposer: UIView {
    /// How its parts stand to each other.
    private enum Form {
        /// The pictures over the words, the buttons beside them.
        case usual
        /// The pictures over the words, the buttons under them: for letters so large that the words need the whole width.
        case tall
        /// Everything side by side: for a phone on its side, where the keyboard leaves no more than a strip of the page.
        case low
    }

    weak var delegate: (any BoardComposerDelegate)?
    /// Whether pictures can go along; a children's board takes words only.
    let takesPictures: Bool
    private(set) var draft = MidgarBoardDraft()
    /// The pictures that were chosen and are still being read.
    var arriving = 0 {
        didSet { showPictures() }
    }

    private let theme: MidgarTheme
    private let text = BoardTextView()
    private let field = UIView()
    private let placeholder: UILabel
    private let counter: UILabel
    private let strip = BoardPictureStrip()
    private lazy var quote = makeQuote()
    private let quoted: BoardQuoteView
    private let addButton = UIButton(configuration: .plain())
    private let sendButton = UIButton(configuration: .filled())
    private let glass: UIVisualEffectView
    private let column = UIStackView.board(.vertical, spacing: 0)
    private let row = UIStackView.board(.horizontal, spacing: 0, alignment: .bottom)
    private let writing = UIStackView.board(.vertical, spacing: 0)
    private let tools = UIStackView.board(.horizontal, spacing: 0, alignment: .center)
    private let gap = UIView()
    private lazy var textHeight = text.heightAnchor.constraint(equalToConstant: 44)
    private lazy var stripWidth = strip.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: 0.4)
    private var form: Form?
    /// Whether the parts are being put together anew, for which the field leaves the screen for a moment.
    private var isArranging = false
    private var letters: UIContentSizeCategory?
    private var fieldSize = CGSize.zero
    /// How high the page lets this get, between the bar at its top and the keyboard.
    var room: CGFloat = 380 {
        didSet { fitText() }
    }

    init(theme: MidgarTheme, takesPictures: Bool) {
        self.theme = theme
        self.takesPictures = takesPictures
        placeholder = .board("", .body, theme.uiSecondaryLabel, theme: theme)
        counter = .board("", .caption, theme.uiSecondaryLabel, theme: theme, lines: 1)
        quoted = BoardQuoteView(theme: theme, lines: 1)
        #if os(iOS)
        glass = MidgarGlass.effectView(fallback: .systemThickMaterial, interactive: true)
        #else
        glass = UIVisualEffectView(effect: UIBlurEffect(style: .systemThickMaterial))
        #endif
        super.init(frame: .zero)
        buildGlass()
        buildText()
        buildButtons()
        sizeButtons()
        arrange()
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The middle of the send button, where the ladybug takes off.
    var takeoff: CGPoint {
        convert(CGPoint(x: sendButton.bounds.midX, y: sendButton.bounds.midY), from: sendButton)
    }

    var isWriting: Bool {
        text.isFirstResponder
    }

    func focus() {
        text.becomeFirstResponder()
    }

    /// A pull down on the field takes the keyboard along, unless there are words above to scroll back to.
    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard let pan = recognizer as? UIPanGestureRecognizer, pan.view === self else {
            return super.gestureRecognizerShouldBegin(recognizer)
        }
        let speed = pan.velocity(in: self)
        return isWriting && speed.y > abs(speed.x) && (!text.isScrollEnabled || text.contentOffset.y <= 0)
    }

    @objc private func pulled(_ pan: UIPanGestureRecognizer) {
        if pan.state == .began {
            text.resignFirstResponder()
        }
    }

    /// Puts a draft into the fields, such as the one the person left last time.
    func show(_ draft: MidgarBoardDraft) {
        self.draft = draft
        if text.text != draft.text {
            text.text = draft.text
        }
        showPictures()
        refresh()
        grow()
    }

    /// What the empty field asks.
    func ask(_ prompt: String) {
        guard prompt != placeholder.text else {
            return
        }
        BoardMotion.exchange(in: placeholder) { placeholder.text = prompt }
        text.accessibilityHint = prompt
        grow()
    }

    /// Shows which message the words answer, over the field.
    func answers(_ message: MidgarBoardQuote?) {
        if let message {
            quoted.show(message)
            quoted.accessibilityLabel = BoardStrings.answers(BoardStrings.said(BoardVoice.name(message.author), BoardVoice.text(message)))
        }
        guard quote.isHidden != (message == nil) else {
            return
        }
        quote.isHidden = message == nil
        if message != nil {
            UIView.performWithoutAnimation { quote.layoutIfNeeded() }
            BoardMotion.appear(quote)
        }
        grow(isOther: true)
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        setNeedsLayout()
    }

    override func layoutSubviews() {
        if form != fittingForm {
            arrange()
        }
        if letters != traitCollection.preferredContentSizeCategory {
            sizeButtons()
        }
        super.layoutSubviews()
        layer.borderWidth = traitCollection.accessibilityContrast == .high ? 1 : 0
        layer.borderColor = theme.uiSecondaryLabel.resolvedColor(with: traitCollection).cgColor
        glass.layoutIfNeeded()
        fitText()
        showCaret()
        liftButtons()
    }

    private var fittingForm: Form {
        guard traitCollection.verticalSizeClass != .compact else {
            return .low
        }
        return traitCollection.isAccessibilitySize ? .tall : .usual
    }
}

// MARK: - Building

private extension BoardComposer {
    static let corner: CGFloat = 26

    func buildGlass() {
        layer.cornerRadius = Self.corner
        layer.cornerCurve = .continuous
        roundGlass()
        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(pulled)))
        fill(with: glass)
        glass.contentView.fill(with: column, insets: NSDirectionalEdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
    }

    /// Glass gives way under a finger, which it can only do while nothing cuts it off at its edge.
    func roundGlass() {
        #if os(iOS)
        if #available(iOS 26, *) {
            glass.cornerConfiguration = .corners(radius: .fixed(Self.corner))
            return
        }
        #endif
        glass.clipsToBounds = true
        glass.layer.cornerRadius = Self.corner
        glass.layer.cornerCurve = .continuous
    }

    func buildText() {
        text.backgroundColor = .clear
        text.font = theme.uiFont(.body)
        text.adjustsFontForContentSizeCategory = true
        text.textColor = theme.uiLabel
        text.tintColor = theme.uiAccent
        text.textContainerInset = UIEdgeInsets(top: 11, left: 4, bottom: 11, right: 4)
        text.isScrollEnabled = false
        text.contentInsetAdjustmentBehavior = .never
        text.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        text.delegate = self
        text.accessibilityLabel = BoardStrings.yourMessage
        text.accessibilityIdentifier = "board.text"
        text.onPictures = takesPictures ? { [weak self] pictures in
            guard let self else { return }
            delegate?.composer(self, received: pictures)
        } : nil
        text.onSend = { [weak self] in self?.send() }
        textHeight.priority = .defaultHigh
        textHeight.isActive = true
        placeholder.isUserInteractionEnabled = false
        placeholder.isAccessibilityElement = false
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        placeholder.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        field.fill(with: text)
        field.addSubview(placeholder)
        NSLayoutConstraint.activate([
            placeholder.topAnchor.constraint(equalTo: field.topAnchor, constant: 11),
            placeholder.bottomAnchor.constraint(lessThanOrEqualTo: field.bottomAnchor, constant: -11),
            placeholder.leadingAnchor.constraint(equalTo: field.leadingAnchor, constant: 9),
            placeholder.trailingAnchor.constraint(equalTo: field.trailingAnchor, constant: -9)
        ])
        strip.onOpen = { [weak self] picture in
            guard let self else { return }
            delegate?.composer(self, opens: picture)
        }
        strip.onRemove = { [weak self] picture in self?.remove(picture) }
        strip.thumbnail = { [weak self] picture in
            guard let self else { return nil }
            return await delegate?.composer(self, thumbnailOf: picture)
        }
    }

    /// What the words answer, and a button to answer nothing in particular after all.
    func makeQuote() -> UIView {
        let close = UIButton(configuration: .plain())
        close.configuration?.image = UIImage(systemName: "xmark.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17))
        close.configuration?.baseForegroundColor = theme.uiSecondaryLabel
        close.configuration?.contentInsets = .zero
        close.accessibilityLabel = BoardStrings.cancelReply
        close.accessibilityIdentifier = "board.cancelReply"
        close.widthAnchor.constraint(equalToConstant: 44).isActive = true
        close.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        close.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            delegate?.composerDropsQuote(self)
            BoardFocus.move(to: text)
        }, for: .primaryActionTriggered)
        quoted.isUserInteractionEnabled = false
        quoted.isAccessibilityElement = true
        quoted.accessibilityTraits = .staticText
        let row = UIStackView.board(.horizontal, spacing: 4, alignment: .center, [quoted, close])
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 0)
        row.isHidden = true
        return row
    }

    /// Everywhere a picture can come from, for a long press on the button that opens the photo library.
    func makeSources() -> UIMenu {
        let paste = UIDeferredMenuElement.uncached { [weak self] show in
            show(UIPasteboard.general.hasImages ? [UIAction(title: BoardStrings.pastePicture, image: UIImage(systemName: "doc.on.clipboard")) { _ in self?.wantPictures(from: .clipboard) }] : [])
        }
        return UIMenu(children: [
            UIAction(title: BoardStrings.photoLibrary, image: UIImage(systemName: "photo.on.rectangle")) { [weak self] _ in self?.wantPictures(from: .library) },
            UIAction(title: BoardStrings.filesApp, image: UIImage(systemName: "folder")) { [weak self] _ in self?.wantPictures(from: .files) },
            paste
        ])
    }

    func wantPictures(from source: BoardPictureSource) {
        delegate?.composerWantsPictures(self, from: source)
    }

    func buildButtons() {
        addButton.configuration?.image = UIImage(systemName: "photo.badge.plus") ?? UIImage(systemName: "photo")
        addButton.configuration?.baseForegroundColor = theme.uiSecondaryLabel
        addButton.configuration?.contentInsets = .zero
        addButton.accessibilityLabel = BoardStrings.addPicture
        addButton.accessibilityIdentifier = "board.addPicture"
        addButton.isHidden = !takesPictures
        addButton.menu = makeSources()
        addButton.addAction(UIAction { [weak self] _ in self?.wantPictures(from: .library) }, for: .primaryActionTriggered)

        sendButton.configuration?.image = UIImage(systemName: "arrow.up")
        sendButton.configuration?.cornerStyle = .capsule
        sendButton.configuration?.contentInsets = .zero
        sendButton.configurationUpdateHandler = { [theme] button in
            let isOn = button.isEnabled
            button.configuration?.baseBackgroundColor = isOn ? theme.uiAccent : theme.uiSecondaryLabel.withAlphaComponent(0.2)
            button.configuration?.baseForegroundColor = isOn ? theme.accent.ink.uiColor : theme.uiSecondaryLabel
            button.configuration?.background.backgroundInsets = NSDirectionalEdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4)
        }
        sendButton.accessibilityLabel = BoardStrings.send
        sendButton.accessibilityIdentifier = "board.send"
        sendButton.addAction(UIAction { [weak self] _ in self?.send() }, for: .primaryActionTriggered)
        for button in [addButton, sendButton] {
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            button.heightAnchor.constraint(equalTo: button.widthAnchor).isActive = true
            button.setContentHuggingPriority(.required, for: .horizontal)
            #if os(iOS)
            button.showsLargeContentViewer = true
            button.addInteraction(UILargeContentViewerInteraction())
            #endif
        }
    }

    func arrange() {
        let form = fittingForm
        let wasWriting = isWriting
        isArranging = true
        defer { isArranging = false }
        self.form = form
        stripWidth.isActive = false
        for stack in [column, row, tools, writing] {
            stack.removeAll()
        }
        switch form {
        case .usual:
            [field, counter].forEach(writing.addArrangedSubview)
            [addButton, writing, sendButton].forEach(row.addArrangedSubview)
            [quote, strip, row].forEach(column.addArrangedSubview)
        case .tall:
            row.addArrangedSubview(field)
            [addButton, counter, gap, sendButton].forEach(tools.addArrangedSubview)
            [quote, strip, row, tools].forEach(column.addArrangedSubview)
        case .low:
            [field, counter].forEach(writing.addArrangedSubview)
            [strip, addButton, writing, sendButton].forEach(row.addArrangedSubview)
            [quote, row].forEach(column.addArrangedSubview)
            stripWidth.isActive = true
        }
        if wasWriting {
            focus()
        }
        strip.isAsWideAsItsPictures = form == .low
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: takesPictures || form == .tall ? 0 : 8, bottom: 0, trailing: 0)
    }
}

// MARK: - Keeping up with the screen and with what is in it

private extension BoardComposer {
    /// Draws the buttons as large as the words, up to a size that leaves the words their room. The system measures a symbol by the text size of the whole phone, so a limit it is told for a button would only shrink the drawing.
    func sizeButtons() {
        let wanted = traitCollection.preferredContentSizeCategory
        letters = wanted
        let traits = UITraitCollection(preferredContentSizeCategory: wanted > .accessibilityMedium ? .accessibilityMedium : wanted)
        let size = UIFontMetrics(forTextStyle: .body).scaledValue(for: 17, compatibleWith: traits)
        addButton.configuration?.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: size, weight: .regular, scale: .large)
        sendButton.configuration?.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: size, weight: .bold, scale: .medium)
    }

    func showPictures() {
        strip.show(draft.pictures, arriving: arriving)
        let isEmpty = draft.pictures.isEmpty && arriving == 0
        guard isEmpty != strip.isHidden else {
            return
        }
        strip.isHidden = isEmpty
        if !isEmpty {
            UIView.performWithoutAnimation { strip.layoutIfNeeded() }
            BoardMotion.appear(strip)
        }
        grow(isOther: true)
    }

    func refresh() {
        placeholder.isHidden = !text.text.isEmpty
        let left = MidgarBoardModel.maximumCharacters - draft.text.unicodeScalars.count
        counter.isHidden = left > 300
        counter.text = left < 0 ? BoardStrings.charactersTooMany(-left) : BoardStrings.charactersLeft(left)
        counter.textColor = left < 0 ? theme.uiDestructive : theme.uiSecondaryLabel
        let isReady = draft.saysSomething && left >= 0 && arriving == 0
        guard isReady != sendButton.isEnabled else {
            return
        }
        BoardMotion.exchange(in: sendButton) {
            sendButton.isEnabled = isReady
            sendButton.updateConfiguration()
        }
    }

    /// The tallest the field may get. Words scroll after two fifths of the room or a few lines, while what the empty field asks may take all there is, and one line always shows.
    var tallest: CGFloat {
        let left = room - heightWithoutField
        return max(line, placeholder.isHidden ? min(left, max(110, min(240, room * 0.4))) : left)
    }

    /// The height of the field with one line in it.
    var line: CGFloat {
        ceil(text.font?.lineHeight ?? 22) + 22
    }

    /// What the pictures, the buttons and the edges take, where they are not beside the field.
    var heightWithoutField: CGFloat {
        let others: [UIView] = switch form {
        case .tall: [quote, strip, tools]
        case .low: [quote, counter]
        case .usual, nil: [quote, strip, counter]
        }
        return others.filter { !$0.isHidden }.reduce(8) { $0 + $1.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height }
    }

    /// Makes the field as tall as its words, up to a limit after which they scroll.
    func fitText() {
        guard text.bounds.width > 0 else {
            return
        }
        let width = text.bounds.width
        let words = text.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        let prompt = placeholder.isHidden ? 0 : placeholder.sizeThatFits(CGSize(width: width - 18, height: .greatestFiniteMagnitude)).height + 22
        let wanted = max(44, ceil(max(words, prompt)))
        let height = min(wanted, tallest)
        text.isScrollEnabled = wanted > height
        if abs(textHeight.constant - height) > 0.5 {
            textHeight.constant = height
        }
    }

    /// Finds the field's new height and lets everything move there together, the page above it included. The same height moves nothing, so the letters stay still while somebody writes.
    /// - Parameter isOther: Whether something else already changed what this takes.
    func grow(isOther: Bool = false) {
        let before = textHeight.constant
        fitText()
        guard window != nil, let page = superview, isOther || textHeight.constant != before else {
            return
        }
        setNeedsLayout()
        BoardMotion.settle { page.layoutIfNeeded() }
    }

    /// Puts the buttons beside the middle of the last line, which is higher than they are where the letters are large.
    func liftButtons() {
        for button in [addButton, sendButton] {
            let lift = form == .tall ? 0 : max(0, (line - button.bounds.height) / 2)
            if abs(button.transform.ty + lift) > 0.5 {
                button.transform = CGAffineTransform(translationX: 0, y: -lift)
            }
        }
    }

    /// Keeps the line that is being written on screen when the field got another size, as it does when the phone is turned.
    func showCaret() {
        guard text.bounds.size != fieldSize else {
            return
        }
        fieldSize = text.bounds.size
        if text.isScrollEnabled, text.isFirstResponder {
            text.scrollRangeToVisible(text.selectedRange)
        }
    }

    func send() {
        guard sendButton.isEnabled else {
            return
        }
        delegate?.composerSends(self)
    }

    /// Takes a picture out again and leads a screen reader to the next one, or to the words after the last.
    func remove(_ picture: MidgarBoardPicture) {
        let place = draft.pictures.firstIndex(of: picture) ?? 0
        draft.pictures.removeAll { $0 == picture }
        showPictures()
        refresh()
        delegate?.composer(self, removes: picture)
        BoardFocus.move(to: strip.remover(near: place) ?? text)
    }
}

extension BoardComposer: UITextViewDelegate {
    func textViewDidChange(_ textView: UITextView) {
        draft.text = textView.text
        refresh()
        grow()
        delegate?.composer(self, changed: draft)
    }

    func textViewShouldBeginEditing(_ textView: UITextView) -> Bool {
        delegate?.composerWakes(self)
        return true
    }

    func textViewDidEndEditing(_ textView: UITextView) {
        if !isArranging {
            delegate?.composerRests(self)
        }
    }
}

/// A text view that also takes pictures from the clipboard and sends with Command and Return.
final class BoardTextView: UITextView {
    var onPictures: (([UIImage]) -> Void)?
    var onSend: (() -> Void)?

    override var keyCommands: [UIKeyCommand]? {
        let send = UIKeyCommand(title: BoardStrings.send, action: #selector(sendPressed), input: "\r", modifierFlags: .command)
        send.wantsPriorityOverSystemBehavior = true
        return [send]
    }

    @objc private func sendPressed() {
        onSend?()
    }

    /// The gesture that leaves things for people who use VoiceOver puts the keyboard away before it closes anything.
    override func accessibilityPerformEscape() -> Bool {
        isFirstResponder ? resignFirstResponder() : super.accessibilityPerformEscape()
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(paste(_:)), onPictures != nil, UIPasteboard.general.hasImages {
            return true
        }
        return super.canPerformAction(action, withSender: sender)
    }

    override func paste(_ sender: Any?) {
        guard let onPictures, UIPasteboard.general.hasImages, !UIPasteboard.general.hasStrings else {
            super.paste(sender)
            return
        }
        onPictures(UIPasteboard.general.images ?? [])
    }
}
#endif
