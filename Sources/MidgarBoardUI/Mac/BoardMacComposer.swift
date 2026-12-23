#if os(macOS)
import AppKit
import MidgarBoard
import MidgarUI

@MainActor
protocol BoardMacComposerDelegate: AnyObject {
    func composer(_ composer: BoardMacComposer, changed draft: MidgarBoardDraft)
    func composerSends(_ composer: BoardMacComposer)
    func composerChoosesFiles(_ composer: BoardMacComposer)
    func composerPastesPictures(_ composer: BoardMacComposer)
    func composer(_ composer: BoardMacComposer, opens picture: MidgarBoardPicture)
    func composer(_ composer: BoardMacComposer, removes picture: MidgarBoardPicture)
    func composer(_ composer: BoardMacComposer, thumbnailOf picture: MidgarBoardPicture) async -> NSImage?
    func composerChangedHeight(_ composer: BoardMacComposer)
    /// The person no longer answers the one message they had chosen.
    func composerDropsQuote(_ composer: BoardMacComposer)
}

/// Where the person writes on the Mac: the pictures that go along, the words, and one button to send, which Command and Return press as well.
final class BoardMacComposer: BoardMacView {
    weak var delegate: (any BoardMacComposerDelegate)?
    /// Whether pictures can go along; a children's board takes words only.
    let takesPictures: Bool
    private(set) var draft = MidgarBoardDraft()
    /// The pictures that were chosen and are still being read.
    var arriving = 0 {
        didSet {
            refresh()
            delegate?.composerChangedHeight(self)
        }
    }

    private static let side: CGFloat = 30
    private static let tallest: CGFloat = 170

    private let ground: BoardMacGround
    private let text = BoardMacField.make()
    private let scroll = NSScrollView()
    private let placeholder: BoardMacLabel
    private let counter: BoardMacLabel
    private let spinner = NSProgressIndicator()
    private lazy var quote = BoardMacQuote(theme: theme)
    private lazy var unquote = BoardMacIconButton(symbol: "xmark.circle.fill", label: BoardStrings.cancelReply, size: 13, side: 22) { [weak self] _ in
        guard let self else { return }
        delegate?.composerDropsQuote(self)
        focus()
    }
    private var hasQuote = false
    private var tiles: [(tile: BoardMacTile, remove: BoardMacIconButton)] = []
    private lazy var addButton = BoardMacIconButton(symbol: "photo.badge.plus", label: BoardStrings.addPicture, size: 15, side: Self.side) { [weak self] in self?.offerPictures(at: $0) }
    private lazy var sendButton = BoardMacIconButton(symbol: "arrow.up", label: BoardStrings.send, size: 13, weight: .bold, side: Self.side - 4) { [weak self] _ in self?.send() }

    init(theme: MidgarTheme, takesPictures: Bool) {
        self.takesPictures = takesPictures
        ground = BoardMacGround(theme.nsSurface, radius: 19, theme: theme, isRaised: true)
        placeholder = .make("", .body, theme.nsSecondaryLabel, theme: theme, lines: 1)
        counter = .make("", .caption, theme.nsSecondaryLabel, theme: theme, lines: 1)
        super.init(theme: theme)
        build()
        refresh()
    }

    func focus() {
        window?.makeFirstResponder(text)
    }

    /// The middle of the send button, where the ladybug takes off.
    var takeoff: CGPoint {
        CGPoint(x: sendButton.frame.midX, y: sendButton.frame.midY)
    }

    /// Puts a draft into the fields, such as the one the person left last time.
    func show(_ draft: MidgarBoardDraft) {
        self.draft = draft
        if text.string != draft.text {
            text.string = draft.text
        }
        refresh()
        delegate?.composerChangedHeight(self)
    }

    /// Shows which message the words answer, over the field.
    func answers(_ message: MidgarBoardQuote?) {
        message.map { quote.show($0) }
        guard hasQuote != (message != nil) else {
            return
        }
        hasQuote = message != nil
        unquote.contentTintColor = theme.nsSecondaryLabel
        for part in [quote, unquote] {
            hasQuote ? addSubview(part) : part.removeFromSuperview()
        }
        delegate?.composerChangedHeight(self)
    }

    /// What the empty field asks.
    func ask(_ prompt: String) {
        placeholder.stringValue = prompt
        text.setAccessibilityPlaceholderValue(prompt)
        needsLayout = true
    }

    private func build() {
        text.font = theme.nsFont(.body)
        text.textColor = theme.nsLabel
        text.insertionPointColor = theme.nsAccent
        text.delegate = self
        text.setAccessibilityLabel(BoardStrings.yourMessage)
        text.onPictures = takesPictures ? { [weak self] in
            guard let self else { return }
            delegate?.composerPastesPictures(self)
        } : nil
        scroll.documentView = text
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        placeholder.staySilent()
        addButton.contentTintColor = theme.nsSecondaryLabel
        addButton.isHidden = !takesPictures
        sendButton.keyEquivalent = "\r"
        sendButton.keyEquivalentModifierMask = .command
        sendButton.toolTip = "\(BoardStrings.send) (⌘↩)"
        spinner.style = .spinning
        spinner.controlSize = .small
        [ground, placeholder, scroll, counter, spinner, addButton, sendButton].forEach(addSubview)
    }

    // MARK: Layout

    override func fit(_ width: CGFloat) -> CGFloat {
        let edge: CGFloat = 4
        var y = edge
        if hasQuote {
            let size = quote.size(in: width - 60)
            place(quote, x: 14, y: y + 6, size: CGSize(width: width - 60, height: size.height), in: width)
            place(unquote, x: width - 32, y: y + 6 + (size.height - 22) / 2, size: CGSize(width: 22, height: 22), in: width)
            y += size.height + 8
        }
        if !tiles.isEmpty || arriving > 0 {
            y += placeTiles(at: y + 6, in: width) + 6
        }
        let start = takesPictures ? edge + Self.side + 2 : 12
        let room = width - start - Self.side - edge - 4
        let wanted = text.height(in: room)
        let tall = min(max(Self.side, wanted), Self.tallest)
        place(scroll, x: start, y: y, size: CGSize(width: room, height: tall), in: width)
        text.setFrameSize(CGSize(width: room, height: max(tall, wanted)))
        place(placeholder, x: start + 5, y: y + (Self.side - placeholder.size(in: room - 10).height) / 2, size: CGSize(width: room - 10, height: placeholder.size(in: room - 10).height), in: width)
        let foot = y + tall - Self.side
        place(addButton, x: edge + 2, y: foot, size: CGSize(width: Self.side, height: Self.side), in: width)
        place(sendButton, x: width - edge - Self.side + 2, y: foot + 2, size: CGSize(width: Self.side - 4, height: Self.side - 4), in: width)
        y += tall + edge
        if !counter.isHidden {
            let size = counter.size(in: room)
            place(counter, x: start + 5, y: y - 2, size: size, in: width)
            y += size.height + 2
        }
        ground.frame = CGRect(x: 0, y: 0, width: width, height: y)
        return y
    }

    /// Lays the pictures side by side, all of them smaller where the window is narrow.
    private func placeTiles(at top: CGFloat, in width: CGFloat) -> CGFloat {
        let wish = tiles.reduce(CGFloat(arriving > 0 ? 30 : 0)) { $0 + $1.tile.size.width + 8 }
        let scale = min(1, (width - 28) / max(1, wish))
        var x: CGFloat = 12
        var tall: CGFloat = arriving > 0 ? 40 : 0
        for (tile, remove) in tiles {
            let size = CGSize(width: tile.size.width * scale, height: tile.size.height * scale)
            place(tile, x: x, y: top, size: size, in: width)
            place(remove, x: x + size.width - 20, y: top + 2, size: CGSize(width: 18, height: 18), in: width)
            x += size.width + 8
            tall = max(tall, size.height)
        }
        spinner.isHidden = arriving == 0
        place(spinner, x: x + 4, y: top + (tall - 16) / 2, size: CGSize(width: 16, height: 16), in: width)
        return tall
    }

    // MARK: Keeping up with what is in it

    private func refresh() {
        placeholder.isHidden = !text.string.isEmpty
        let left = MidgarBoardModel.maximumCharacters - draft.text.unicodeScalars.count
        counter.isHidden = left > 300
        counter.stringValue = left < 0 ? BoardStrings.charactersTooMany(-left) : BoardStrings.charactersLeft(left)
        counter.textColor = left < 0 ? theme.nsDestructive : theme.nsSecondaryLabel
        let isReady = draft.saysSomething && left >= 0 && arriving == 0
        sendButton.isEnabled = isReady
        sendButton.ground = isReady ? theme.nsAccent : theme.nsSecondaryLabel.withAlphaComponent(0.18)
        sendButton.contentTintColor = isReady ? theme.accent.ink.nsColor : theme.nsSecondaryLabel
        arriving > 0 ? spinner.startAnimation(nil) : spinner.stopAnimation(nil)
        spinner.isHidden = arriving == 0
        showPictures()
    }

    /// Shows the pictures that go along. One that was there keeps its tile, so it does not blink.
    private func showPictures() {
        guard draft.pictures != tiles.map(\.tile.picture) else {
            return
        }
        for (tile, remove) in tiles where !draft.pictures.contains(tile.picture) {
            tile.removeFromSuperview()
            remove.removeFromSuperview()
        }
        tiles = draft.pictures.map { picture in tiles.first { $0.tile.picture == picture } ?? makeTile(picture) }
        for (index, (tile, remove)) in tiles.enumerated() {
            tile.name = BoardStrings.picture(index + 1, of: tiles.count)
            remove.name = "\(BoardStrings.removePicture), \(tile.name)"
        }
    }

    private func makeTile(_ picture: MidgarBoardPicture) -> (tile: BoardMacTile, remove: BoardMacIconButton) {
        let tile = BoardMacTile(picture, height: 74, theme: theme) { [weak self] in
            guard let self else { return }
            delegate?.composer(self, opens: picture)
        }
        tile.load { [weak self] in
            guard let self else { return nil }
            return await delegate?.composer(self, thumbnailOf: picture)
        }
        let remove = BoardMacIconButton(symbol: "xmark", label: BoardStrings.removePicture, size: 9, weight: .bold, side: 18) { [weak self] in self?.remove(picture, with: $0) }
        remove.ground = NSColor.black.withAlphaComponent(0.6)
        remove.contentTintColor = .white
        addSubview(tile)
        addSubview(remove)
        return (tile, remove)
    }

    /// Takes a picture out again. The keyboard goes from its button to the next one, or to the words after the last.
    private func remove(_ picture: MidgarBoardPicture, with button: NSButton) {
        let place = draft.pictures.firstIndex(of: picture) ?? 0
        BoardMacFocus.lead(from: button) {
            draft.pictures.removeAll { $0 == picture }
            refresh()
            delegate?.composer(self, removes: picture)
            delegate?.composerChangedHeight(self)
            return tiles.isEmpty ? text : tiles[min(place, tiles.count - 1)].remove
        }
    }

    private func send() {
        guard sendButton.isEnabled else {
            return
        }
        delegate?.composerSends(self)
    }

    /// The two ways a picture gets in besides dragging it: from a file, or from the clipboard, where a screenshot often is.
    private func offerPictures(at button: NSButton) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let choose = NSMenuItem(title: BoardStrings.chooseFile, action: #selector(chooseFiles), keyEquivalent: "")
        let paste = NSMenuItem(title: BoardStrings.pastePicture, action: #selector(pastePictures), keyEquivalent: "")
        paste.isEnabled = BoardMacPictures.isOffered(by: .general)
        for (item, symbol) in [(choose, "folder"), (paste, "doc.on.clipboard")] {
            item.target = self
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: CGPoint(x: 0, y: -6 - menu.size.height), in: button)
    }

    @objc private func chooseFiles() {
        delegate?.composerChoosesFiles(self)
    }

    @objc private func pastePictures() {
        delegate?.composerPastesPictures(self)
    }
}

extension BoardMacComposer: NSTextViewDelegate {
    func textDidChange(_ notification: Notification) {
        draft.text = text.string
        refresh()
        delegate?.composer(self, changed: draft)
        delegate?.composerChangedHeight(self)
    }
}

/// A plain text field of several lines that hands on pictures from the clipboard.
final class BoardMacField: NSTextView {
    var onPictures: (() -> Void)?

    static func make() -> BoardMacField {
        let field = BoardMacField(usingTextLayoutManager: false)
        field.isRichText = false
        field.importsGraphics = false
        field.allowsUndo = true
        field.drawsBackground = false
        field.isContinuousSpellCheckingEnabled = true
        field.textContainerInset = NSSize(width: 0, height: 7)
        field.textContainer?.widthTracksTextView = true
        field.isVerticallyResizable = false
        return field
    }

    /// How tall the words are in a field of this width.
    func height(in width: CGFloat) -> CGFloat {
        guard let textContainer, let layoutManager else {
            return 0
        }
        textContainer.size = CGSize(width: width, height: .greatestFiniteMagnitude)
        layoutManager.ensureLayout(for: textContainer)
        return ceil(layoutManager.usedRect(for: textContainer).height) + textContainerInset.height * 2
    }

    /// Takes words that are dragged here, and leaves files and pictures to the page around it.
    override var acceptableDragTypes: [NSPasteboard.PasteboardType] {
        [.string]
    }

    override func paste(_ sender: Any?) {
        if let onPictures, BoardMacPictures.isOffered(by: .general) {
            onPictures()
        } else {
            pasteAsPlainText(sender)
        }
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(paste(_:)), onPictures != nil, BoardMacPictures.isOffered(by: .general) {
            return true
        }
        return super.validateUserInterfaceItem(item)
    }

    /// Lets the Tab key leave the field, since nobody indents a bug report.
    override func insertTab(_ sender: Any?) {
        window?.selectNextKeyView(sender)
    }

    override func insertBacktab(_ sender: Any?) {
        window?.selectPreviousKeyView(sender)
    }
}
#endif
