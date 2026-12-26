#if os(macOS)
import AppKit
import MidgarBoard
import MidgarCore
import MidgarUI

/// What a row of a conversation can ask of its page.
@MainActor
protocol BoardMacRowDelegate: AnyObject {
    /// Whether a row may lead out of the app, to a web page or the App Store.
    var rowsLeadOut: Bool { get }
    func rowOpens(_ picture: MidgarBoardPicture, among pictures: [MidgarBoardPicture])
    func rowThumbnail(of picture: MidgarBoardPicture) async -> NSImage?
    func rowRetries(_ letter: UUID)
    func rowStartsOver(_ letter: UUID)
    func rowWithdraws(_ letter: UUID)
    func rowAnswers(_ choice: String)
    func rowLetsHelper(_ isOn: Bool)
    func rowSettles(_ outcome: MidgarBoardOutcome)
    func rowChangedHeight()
    /// Has a screen reader read out what a row shows now.
    func rowSays(_ words: String)
    /// Begins an answer to a message.
    func rowReplies(to seq: Int)
    /// Goes to the message another one answers.
    func rowShows(_ seq: Int)
    /// Whether messages take a heart or another reaction; a children's board has words only.
    var rowsTakeReactions: Bool { get }
    func rowReacts(_ reaction: MidgarBoardReaction?, to seq: Int)
}

/// A message's words: they can be selected, and their links clicked.
final class BoardMacWords: NSTextView {
    /// What stands over the system's own entries in the menu of the words.
    var extras: () -> [NSMenuItem] = { [] }
    private(set) var links: [URL] = []

    static func make() -> BoardMacWords {
        let view = BoardMacWords(usingTextLayoutManager: false)
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = false
        view.isVerticallyResizable = false
        view.setAccessibilityElement(false)
        return view
    }

    func show(_ markup: BoardMarkup, font: NSFont, color: NSColor, link: NSColor) {
        let paragraph = NSMutableParagraphStyle()
        switch BoardDirection(of: markup.words) {
        case .leftToRight: paragraph.alignment = .left
        case .rightToLeft: paragraph.alignment = .right
        case nil: paragraph.alignment = .natural
        }
        let words = NSMutableAttributedString(attributedString: markup.attributed(font: font, color: color))
        words.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: words.length))
        links = markup.links.map(\.url)
        linkTextAttributes = [.foregroundColor: link, .underlineStyle: NSUnderlineStyle.single.rawValue, .cursor: NSCursor.pointingHand]
        selectedTextAttributes = [.backgroundColor: color.withAlphaComponent(0.2)]
        textStorage?.setAttributedString(words)
    }

    /// The room the words take when they may be this wide. The words are laid out in just that room.
    func size(in width: CGFloat) -> CGSize {
        let wish = used(in: width)
        return wish.width < width ? used(in: wish.width) : wish
    }

    /// Lays the words out in a room and measures them line by line, because `usedRect(for:)` answers with the whole room once a layout has been done again.
    private func used(in width: CGFloat) -> CGSize {
        guard let textContainer, let layoutManager else {
            return .zero
        }
        textContainer.size = CGSize(width: width, height: .greatestFiniteMagnitude)
        layoutManager.ensureLayout(for: textContainer)
        var lines = CGRect.null
        layoutManager.enumerateLineFragments(forGlyphRange: layoutManager.glyphRange(for: textContainer)) { _, line, _, _, _ in
            lines = lines.union(line)
        }
        return lines.isNull ? .zero : CGSize(width: ceil(lines.width), height: ceil(lines.maxY))
    }

    override func clicked(onLink link: Any, at index: Int) {
        guard let url = link as? URL, MidgarLinkDoor.open(url) else {
            return super.clicked(onLink: link, at: index)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        for (index, item) in (extras() + [.separator()]).enumerated() {
            menu.insertItem(item, at: index)
        }
        return menu
    }
}

/// One message: the person's on the trailing side in the app's accent, everyone else's on the leading side.
final class BoardMacBubble: BoardMacView {
    private let id: MidgarBoardRow.ID
    private weak var delegate: (any BoardMacRowDelegate)?
    private let name: BoardMacLabel
    private let face = BoardMacLadybug()
    private let ground: BoardMacGround
    private let words = BoardMacWords.make()
    private let foot: BoardMacLabel
    private let speaker = BoardMacSpeaker()
    private lazy var quote = BoardMacQuote(theme: theme) { [weak self] in
        self?.content?.bubble.quote.map { self?.delegate?.rowShows($0.seq) }
    }
    private lazy var badge = BoardMacBadge(theme: theme) { [weak self] in self?.react(nil) }
    private lazy var tools = BoardMacTools(theme: theme, onReply: { [weak self] in self?.reply() }, onReact: { [weak self] in self?.offerReactions(at: $0) })
    private var hovering: NSTrackingArea?
    private var tiles: [BoardMacTile] = []
    private var buttons: [BoardMacButton] = []
    private var repaired: MidgarBoardRefusal?
    private var content: (bubble: MidgarBoardBubble, place: BoardPlace)?
    private var showsOriginal = false
    private var hasQuote = false
    private var hasBadge = false

    init(id: MidgarBoardRow.ID, theme: MidgarTheme, delegate: any BoardMacRowDelegate) {
        self.id = id
        self.delegate = delegate
        name = .make("", .caption, theme.nsSecondaryLabel, theme: theme, lines: 1)
        foot = .make("", .caption, theme.nsSecondaryLabel, theme: theme)
        ground = BoardMacGround(theme.nsSurface, radius: 15, theme: theme)
        super.init(theme: theme)
        [face, name, ground, words, foot, speaker].forEach(addSubview)
        name.staySilent()
        foot.staySilent()
        words.extras = { [weak self] in self?.menuItems() ?? [] }
    }

    func show(_ bubble: MidgarBoardBubble, at place: BoardPlace) {
        guard content?.bubble != bubble || content?.place != place else {
            return
        }
        let isFirst = content == nil
        content = (bubble, place)
        refresh()
        if !isFirst {
            delegate?.rowChangedHeight()
        }
    }

    private var isMine: Bool {
        content?.bubble.author == .person
    }

    private func refresh() {
        guard let (message, place) = content else {
            return
        }
        name.stringValue = BoardVoice.name(message.author)
        name.isHidden = isMine || !place.isFirst
        face.isHidden = name.isHidden || message.author != .helper
        ground.color = isMine ? theme.nsAccent : theme.nsSurface
        let markup = markup(message)
        let ink = isMine ? theme.accent.ink.nsColor : theme.nsLabel
        words.show(markup, font: theme.nsFont(.body), color: ink, link: isMine ? ink : theme.accentWords.nsColor)
        words.isHidden = markup.words.isEmpty
        ground.isHidden = markup.words.isEmpty && message.quote == nil
        showQuote(message.quote, ink: isMine ? ink : nil)
        showReaction(message)
        showPictures(of: message)
        let foot = BoardVoice.foot(message, showingOriginal: showsOriginal)
        self.foot.stringValue = foot
        self.foot.textColor = message.isRefused ? theme.nsDestructive : theme.nsSecondaryLabel
        self.foot.alignment = isMine ? (BoardMacDirection.isMirrored ? .left : .right) : .natural
        self.foot.isHidden = !place.isLast && message.delivery == .sent && message.translation == nil && !message.isEdited && !message.isRead
        showButtons(message)
        describe(message)
    }

    private func markup(_ message: MidgarBoardBubble) -> BoardMarkup {
        BoardVoice.markup(message, showingOriginal: showsOriginal, leadsOut: delegate?.rowsLeadOut == true)
    }

    private func showQuote(_ quoted: MidgarBoardQuote?, ink: NSColor?) {
        guard let quoted else {
            if hasQuote {
                quote.removeFromSuperview()
            }
            hasQuote = false
            return
        }
        hasQuote = true
        if quote.superview == nil {
            addSubview(quote, positioned: .above, relativeTo: words)
        }
        quote.show(quoted, ink: ink)
    }

    private func showReaction(_ message: MidgarBoardBubble) {
        let reaction = message.mine ?? message.his
        defer { hasBadge = reaction != nil }
        guard let reaction else {
            if hasBadge {
                badge.removeFromSuperview()
            }
            return
        }
        if badge.superview == nil {
            addSubview(badge)
        }
        badge.show(reaction, isMine: message.mine != nil)
    }

    // MARK: Layout

    override func fit(_ width: CGFloat) -> CGFloat {
        let widest = min(460, width * 0.84)
        var y: CGFloat = 0
        if !name.isHidden {
            let size = name.size(in: widest)
            let start: CGFloat = face.isHidden ? 2 : 22
            place(face, x: 2, y: y, size: CGSize(width: 16, height: 16), in: width)
            place(name, x: start, y: y + max(0, (16 - size.height) / 2), size: size, in: width)
            y += 20
        }
        y = placeTiles(at: y, in: width)
        if !ground.isHidden {
            y += placeWords(at: y, widest: widest, in: width)
        }
        if hasBadge {
            let size = badge.size
            let x = isMine ? width - size.width - 8 : 8
            place(badge, x: x, y: y - 8, size: size, in: width)
            y += size.height - 8
        }
        if !foot.isHidden {
            let size = foot.size(in: widest)
            place(foot, x: isMine ? width - size.width - 2 : 2, y: y + 3, size: size, in: width)
            y += size.height + 3
        }
        speaker.frame = speakerFrame
        for button in buttons {
            let size = button.size(in: widest)
            place(button, x: width - size.width - 2, y: y + 5, size: size, in: width)
            y += size.height + 5
        }
        return y
    }

    /// Lays the words out in their ground, under what they answer, and answers how tall that is.
    private func placeWords(at y: CGFloat, widest: CGFloat, in width: CGFloat) -> CGFloat {
        let size = words.isHidden ? .zero : words.size(in: widest - 24)
        let quoted = hasQuote ? quote.size(in: widest - 24) : .zero
        let gap: CGFloat = hasQuote && !words.isHidden ? 6 : 0
        let inner = quoted.height + gap + size.height
        let box = CGSize(width: max(size.width, quoted.width) + 24, height: max(30, inner + 14))
        let x = isMine ? width - box.width : 0
        let top = y + (box.height - inner) / 2
        place(ground, x: x, y: y, size: box, in: width)
        if hasQuote {
            place(quote, x: x + 12, y: top, size: CGSize(width: box.width - 24, height: quoted.height), in: width)
        }
        if !words.isHidden {
            place(words, x: x + 12, y: top + quoted.height + gap, size: size, in: width)
        }
        placeTools(beside: x, width: box.width, y: y, height: box.height, in: width)
        return box.height
    }

    /// Where VoiceOver finds the message: on its words, on the line under its pictures, or on the pictures themselves.
    private var speakerFrame: CGRect {
        guard ground.isHidden else {
            return ground.frame
        }
        return foot.isHidden ? tiles.map(\.frame).reduce(.null) { $0.union($1) } : foot.frame
    }

    private func placeTiles(at top: CGFloat, in width: CGFloat) -> CGFloat {
        var y = top
        for start in stride(from: 0, to: tiles.count, by: 2) {
            let pair = tiles[start..<min(start + 2, tiles.count)]
            let used = pair.reduce(-6) { $0 + $1.size.width + 6 }
            var x = isMine ? width - used : 0
            for tile in pair {
                place(tile, x: x, y: y, size: tile.size, in: width)
                x += tile.size.width + 6
            }
            y += (pair.map(\.size.height).max() ?? 0) + 6
        }
        return y
    }

    // MARK: Pictures and buttons

    private func showPictures(of message: MidgarBoardBubble) {
        let pictures = message.pictures
        guard pictures.map(\.id) != tiles.map(\.picture.id) else {
            return
        }
        tiles.forEach { $0.removeFromSuperview() }
        tiles = pictures.enumerated().map { index, picture in
            let tile = BoardMacTile(picture, height: pictures.count == 1 ? 170 : 120, theme: theme) { [weak self] in
                self?.delegate?.rowOpens(picture, among: pictures)
            }
            tile.name = BoardStrings.picture(index + 1, of: pictures.count)
            tile.load { [weak self] in await self?.delegate?.rowThumbnail(of: picture) }
            addSubview(tile)
            return tile
        }
    }

    /// What the person can do about a message the board would not take. The buttons stay as long as the reason does, so that the keyboard can rest on them.
    private func showButtons(_ message: MidgarBoardBubble) {
        let refusal: MidgarBoardRefusal? = if case .refused(let refusal) = message.delivery { refusal } else { nil }
        guard refusal != repaired else {
            return
        }
        repaired = refusal
        buttons.forEach { $0.removeFromSuperview() }
        buttons = []
        guard let refusal, case .written(let letter) = id else {
            return
        }
        switch refusal {
        case .gone, .full:
            buttons.append(BoardMacButton(BoardStrings.startNewConversation, kind: .plain, theme: theme) { [weak self] in self?.delegate?.rowStartsOver(letter) })
        case .unacceptable, .nameless:
            buttons.append(BoardMacButton(BoardStrings.tryAgain, kind: .plain, theme: theme) { [weak self] in self?.delegate?.rowRetries(letter) })
        case .blocked:
            break
        }
        buttons.append(BoardMacButton(BoardStrings.delete, kind: .destructive, theme: theme) { [weak self] in self?.delegate?.rowWithdraws(letter) })
        buttons.forEach(addSubview)
    }

    // MARK: Reading aloud, copying and translating

    private func describe(_ message: MidgarBoardBubble) {
        speaker.setAccessibilityValue(BoardVoice.spoken(message, showingOriginal: showsOriginal))
        var actions = answering(message)
        actions.append(NSAccessibilityCustomAction(name: BoardStrings.copy) { [weak self] in
            self?.copyWords()
            return true
        })
        if message.translation != nil {
            actions.append(NSAccessibilityCustomAction(name: flipTitle) { [weak self] in
                self?.flip()
                return true
            })
        }
        actions += words.links.map { link in
            NSAccessibilityCustomAction(name: link.absoluteString) { MidgarLinkDoor.open(link) || NSWorkspace.shared.open(link) }
        }
        speaker.setAccessibilityCustomActions(actions)
    }

    /// The message itself, then its pictures and what can be done about it.
    override func accessibilityChildren() -> [Any]? {
        NSAccessibility.unignoredChildren(from: [speaker] + tiles + buttons)
    }

    private var flipTitle: String {
        showsOriginal ? BoardStrings.showTranslation : BoardStrings.showOriginal
    }

    private func menuItems() -> [NSMenuItem] {
        var items: [NSMenuItem] = []
        if takesReply {
            items.append(BoardMacMenuItem(BoardStrings.reply, symbol: "arrowshape.turn.up.left") { [weak self] in self?.reply() })
        }
        if takesReactions {
            let more = BoardMacMenuItem(BoardStrings.react, symbol: "face.smiling") {}
            more.submenu = reactions()
            items.append(more)
        }
        if content?.bubble.translation != nil {
            items.append(BoardMacMenuItem(flipTitle, symbol: "globe") { [weak self] in self?.flip() })
        }
        return items
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let items = menuItems()
        guard !items.isEmpty else {
            return super.menu(for: event)
        }
        let menu = NSMenu()
        menu.items = items
        return menu
    }

    private func copyWords() {
        guard let message = content?.bubble else {
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markup(message).words, forType: .string)
    }

    private func flip() {
        showsOriginal.toggle()
        refresh()
        delegate?.rowChangedHeight()
        content.map { delegate?.rowSays(BoardVoice.spoken($0.bubble, showingOriginal: showsOriginal)) }
    }
}

// MARK: - Answering and reacting

private extension BoardMacBubble {
    /// Whether the message is on the board, so that another one can answer it.
    var takesReply: Bool {
        content?.bubble.seq != nil
    }

    /// Whether the person can put something on it: on what others wrote, not on their own words.
    var takesReactions: Bool {
        !isMine && takesReply && delegate?.rowsTakeReactions == true
    }

    func reply() {
        content?.bubble.seq.map { delegate?.rowReplies(to: $0) }
    }

    func react(_ reaction: MidgarBoardReaction?) {
        guard takesReactions, let seq = content?.bubble.seq else {
            return
        }
        delegate?.rowReacts(reaction, to: seq)
    }

    func reactions() -> NSMenu {
        let menu = NSMenu()
        let chosen = content?.bubble.mine
        menu.items = MidgarBoardReaction.allCases.map { reaction in
            let item = BoardMacMenuItem(reaction.emoji) { [weak self] in self?.react(reaction == chosen ? nil : reaction) }
            item.state = reaction == chosen ? .on : .off
            return item
        }
        return menu
    }

    func offerReactions(at button: NSView) {
        reactions().popUp(positioning: nil, at: CGPoint(x: 0, y: button.bounds.maxY + 4), in: button)
    }

    func answering(_ message: MidgarBoardBubble) -> [NSAccessibilityCustomAction] {
        var actions: [NSAccessibilityCustomAction] = []
        if takesReply {
            actions.append(NSAccessibilityCustomAction(name: BoardStrings.reply) { [weak self] in
                self?.reply()
                return true
            })
        }
        guard takesReactions else {
            return actions
        }
        actions += MidgarBoardReaction.allCases.filter { $0 != message.mine }.map { reaction in
            NSAccessibilityCustomAction(name: "\(BoardStrings.react) \(reaction.emoji)") { [weak self] in
                self?.react(reaction)
                return true
            }
        }
        if message.mine != nil {
            actions.append(NSAccessibilityCustomAction(name: BoardStrings.removeReaction) { [weak self] in
                self?.react(nil)
                return true
            })
        }
        return actions
    }
}

// MARK: - Under the pointer

extension BoardMacBubble {
    /// Puts the two small buttons beside the message, on the side that is free.
    private func placeTools(beside x: CGFloat, width box: CGFloat, y: CGFloat, height: CGFloat, in width: CGFloat) {
        guard tools.superview != nil else {
            return
        }
        let size = tools.size
        place(tools, x: isMine ? x - size.width - 6 : x + box + 6, y: y + (height - size.height) / 2, size: size, in: width)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        hovering.map(removeTrackingArea)
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hovering = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard takesReply, !ground.isHidden else {
            return
        }
        tools.takesReactions = takesReactions
        addSubview(tools)
        _ = fit(bounds.width)
        BoardMacMotion.appear(tools)
    }

    override func mouseExited(with event: NSEvent) {
        tools.removeFromSuperview()
    }

    /// Shows for a moment that this is the message the person went to.
    func glow() {
        let glow = CABasicAnimation(keyPath: "opacity")
        glow.preferredFrameRateRange = MidgarFrameRate.motion.range()
        (glow.fromValue, glow.toValue, glow.duration, glow.autoreverses, glow.repeatCount) = (1, 0.45, 0.22, true, 2)
        layer?.add(glow, forKey: "glow")
    }
}

/// Lies over a message and says all of it at once: who wrote it, the words, and what became of it. The mouse goes through to the words.
final class BoardMacSpeaker: NSView {
    init() {
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

/// A picture as a small tile that opens it.
final class BoardMacTile: NSButton {
    let picture: MidgarBoardPicture
    let size: CGSize
    private let act: @MainActor () -> Void
    private let ground: NSColor
    private var shown: NSImage? {
        didSet { needsDisplay = true }
    }

    init(_ picture: MidgarBoardPicture, height: CGFloat, theme: MidgarTheme, action: @escaping @MainActor () -> Void) {
        self.picture = picture
        act = action
        ground = theme.nsSecondaryLabel.withAlphaComponent(0.15)
        let ratio = CGFloat(max(1, picture.width)) / CGFloat(max(1, picture.height))
        size = CGSize(width: min(height * 1.8, max(height * 0.45, height * ratio)).rounded(), height: height)
        super.init(frame: CGRect(origin: .zero, size: size))
        isBordered = false
        title = ""
        setButtonType(.momentaryChange)
        toolTip = BoardStrings.openPicture
        setAccessibilityHelp(BoardStrings.openPicture)
        target = self
        self.action = #selector(pressed)
    }

    /// What it is called, which changes with its place among the others.
    var name = "" {
        didSet { setAccessibilityLabel(name) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func load(_ thumbnail: @escaping @MainActor () async -> NSImage?) {
        Task { [weak self] in
            self?.shown = await thumbnail()
        }
    }

    @objc private func pressed() {
        act()
    }

    private var shape: NSBezierPath {
        NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10)
    }

    override var focusRingMaskBounds: NSRect {
        bounds
    }

    override func drawFocusRingMask() {
        shape.fill()
    }

    override func draw(_ dirtyRect: NSRect) {
        shape.addClip()
        ground.setFill()
        bounds.fill()
        guard let shown, shown.size.width > 0, shown.size.height > 0 else {
            return
        }
        let scale = max(bounds.width / shown.size.width, bounds.height / shown.size.height)
        let filled = CGSize(width: shown.size.width * scale, height: shown.size.height * scale)
        shown.draw(in: CGRect(x: (bounds.width - filled.width) / 2, y: (bounds.height - filled.height) / 2, width: filled.width, height: filled.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}
#endif
