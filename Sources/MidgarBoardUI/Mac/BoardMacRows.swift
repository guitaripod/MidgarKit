#if os(macOS)
import AppKit
import MidgarBoard
import MidgarUI

/// Something the board says happened, in the middle between the two sides of the conversation.
final class BoardMacNotice: BoardMacView {
    /// What stands before the words: the ladybug for a report that arrived, a symbol for everything after it.
    private(set) var mark: NSView?
    private weak var delegate: (any BoardMacRowDelegate)?
    private let words: BoardMacLabel
    private var update: BoardMacButton?
    private var notice: MidgarBoardNotice?

    init(theme: MidgarTheme, delegate: any BoardMacRowDelegate) {
        self.delegate = delegate
        words = .make("", .subheadline, theme.nsSecondaryLabel, theme: theme)
        super.init(theme: theme)
        addSubview(words)
    }

    func show(_ notice: MidgarBoardNotice, at date: Date) {
        guard notice != self.notice else {
            return
        }
        let isFirst = self.notice == nil
        self.notice = notice
        words.stringValue = BoardVoice.text(notice)
        words.say("\(BoardVoice.text(notice)) \(BoardVoice.time(date))")
        mark?.removeFromSuperview()
        update?.removeFromSuperview()
        let mark = makeMark(notice)
        addSubview(mark)
        self.mark = mark
        let page = delegate?.rowsLeadOut == true ? BoardVoice.update(notice) : nil
        update = page.map { page in
            let button = BoardMacButton(BoardStrings.update, symbol: "arrow.down.app.fill", kind: .main, theme: theme, small: true) { NSWorkspace.shared.open(page) }
            addSubview(button)
            return button
        }
        if !isFirst {
            delegate?.rowChangedHeight()
        }
    }

    override func fit(_ width: CGFloat) -> CGFloat {
        let side: CGFloat = notice == .received ? 26 : 16
        let size = words.size(in: min(420, width - side - 32))
        let used = side + 7 + size.width
        let tall = max(side, size.height)
        let start = (width - used) / 2
        if let mark {
            place(mark, x: start, y: 3 + (tall - side) / 2, size: CGSize(width: side, height: side), in: width)
        }
        place(words, x: start + side + 7, y: 3 + (tall - size.height) / 2, size: size, in: width)
        guard let update else {
            return tall + 6
        }
        let button = update.size(in: width)
        place(update, x: (width - button.width) / 2, y: tall + 10, size: button, in: width)
        return tall + 13 + button.height
    }

    private func makeMark(_ notice: MidgarBoardNotice) -> NSView {
        guard notice != .received else {
            return BoardMacLadybug()
        }
        let look = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        let symbol = NSImageView(image: NSImage(systemSymbolName: BoardVoice.symbol(notice), accessibilityDescription: nil)?.withSymbolConfiguration(look) ?? NSImage())
        symbol.contentTintColor = BoardVoice.isGoodNews(notice) ? theme.nsSuccess : theme.nsSecondaryLabel
        symbol.staySilent()
        return symbol
    }
}

/// Asks once whether the helper may read along. Both answers are equally easy, and nothing goes to it before a yes.
final class BoardMacConsent: BoardMacView {
    private let card: BoardMacCard

    init(theme: MidgarTheme, delegate: any BoardMacRowDelegate) {
        card = BoardMacCard(theme: theme, padding: theme.spacing.l, hasLines: false)
        super.init(theme: theme)
        let title = BoardMacText(.make(BoardStrings.wantAnAnswer, .headline, theme.nsLabel, theme: theme), theme: theme, isHeading: true)
        let offer = BoardMacText(.make(BoardStrings.helperOffer, .body, theme.nsLabel, theme: theme), theme: theme)
        let age = BoardMacText(.make(BoardStrings.helperAge, .footnote, theme.nsSecondaryLabel, theme: theme), theme: theme)
        let yes = BoardMacButton(BoardStrings.helperYes, kind: .main, theme: theme) { [weak delegate] in delegate?.rowLetsHelper(true) }
        let no = BoardMacButton(BoardStrings.helperNo, kind: .quiet, theme: theme) { [weak delegate] in delegate?.rowLetsHelper(false) }
        card.show([(title, 0), (offer, 5), (age, 5), (BoardMacFlow([yes, no], theme: theme, isCentred: false), 14)])
        addSubview(card)
    }

    override func fit(_ width: CGFloat) -> CGFloat {
        let used = min(width, 460)
        let height = card.fit(used)
        place(card, x: (width - used) / 2, y: 0, size: CGSize(width: used, height: height), in: width)
        return height
    }
}

/// Answers of one click: the ones the helper suggests, or whether the bug is gone.
final class BoardMacAnswers: BoardMacView {
    private weak var delegate: (any BoardMacRowDelegate)?
    private let pile: BoardMacPile
    private var choices: [String]?

    init(theme: MidgarTheme, delegate: any BoardMacRowDelegate) {
        self.delegate = delegate
        pile = BoardMacPile(theme: theme)
        super.init(theme: theme)
        addSubview(pile)
    }

    var isEnabled = true {
        didSet { pile.pieces.flatMap(\.view.subviews).compactMap { $0 as? NSButton }.forEach { $0.isEnabled = isEnabled } }
    }

    func show(_ choices: [String]) {
        guard choices != self.choices else {
            return
        }
        self.choices = choices
        pile.show([(BoardMacFlow(choices.map { choice in
            BoardMacButton(choice, kind: .quiet, theme: theme) { [weak self] in self?.delegate?.rowAnswers(choice) }
        }, theme: theme), 0)])
    }

    /// Asks whether it is gone.
    func showVerdict() {
        guard choices == nil else {
            return
        }
        choices = []
        let question = BoardMacText(.make(BoardStrings.isItGone, .headline, theme.nsLabel, theme: theme), theme: theme, isCentred: true, isHeading: true)
        let gone = BoardMacButton(BoardStrings.itIsGone, symbol: "checkmark", kind: .main, theme: theme) { [weak self] in self?.delegate?.rowSettles(.gone) }
        let still = BoardMacButton(BoardStrings.stillHappening, kind: .quiet, theme: theme) { [weak self] in self?.delegate?.rowSettles(.still) }
        pile.show([(question, 0), (BoardMacFlow([gone, still], theme: theme), 9)])
    }

    override func fit(_ width: CGFloat) -> CGFloat {
        let height = pile.fit(width)
        pile.frame = CGRect(x: 0, y: 0, width: width, height: height)
        return height
    }
}

/// Says that the helper is reading or that Marcus is typing, with three dots that breathe; under Reduce Motion they are still.
final class BoardMacWriting: BoardMacView {
    enum Writer {
        case helper, marcus
    }

    private let face = BoardMacLadybug()
    private let name: BoardMacLabel
    private let ground: BoardMacGround
    private let dots = BoardDots()
    private let holder = BoardMacStage()
    private let words: BoardMacLabel
    private var wiggling: Task<Void, Never>?

    init(_ writer: Writer, theme: MidgarTheme) {
        name = .make(writer == .helper ? BoardStrings.helperName : BoardStrings.marcus, .caption, theme.nsSecondaryLabel, theme: theme, lines: 1)
        ground = BoardMacGround(theme.nsSurface, radius: 15, theme: theme)
        words = .make(writer == .helper ? BoardStrings.readingYourWords : BoardStrings.marcusIsWriting, .body, theme.nsSecondaryLabel, theme: theme)
        super.init(theme: theme)
        face.isHidden = writer == .marcus
        name.staySilent()
        holder.layer?.addSublayer(dots.layer)
        [face, name, ground, holder, words].forEach(addSubview)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(breathe), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    override func fit(_ width: CGFloat) -> CGFloat {
        let title = name.size(in: width - 24)
        place(face, x: 2, y: 0, size: CGSize(width: 16, height: 16), in: width)
        place(name, x: face.isHidden ? 2 : 22, y: max(0, (16 - title.height) / 2), size: title, in: width)
        let size = words.size(in: width - 24 - BoardDots.size.width - 9)
        let tall = max(30, size.height + 14)
        place(ground, x: 0, y: 20, size: CGSize(width: size.width + 33 + BoardDots.size.width, height: tall), in: width)
        place(holder, x: 12, y: 20 + (tall - BoardDots.size.height) / 2, size: BoardDots.size, in: width)
        place(words, x: 21 + BoardDots.size.width, y: 20 + (tall - size.height) / 2, size: size, in: width)
        return 20 + tall
    }

    override func updateLayer() {
        super.updateLayer()
        dots.paint(theme.nsSecondaryLabel.cgColor)
    }

    override var wantsUpdateLayer: Bool {
        true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        breathe()
    }

    @objc private func breathe() {
        wiggling?.cancel()
        let isAlive = window != nil && !BoardMacMotion.isReduced
        dots.setBreathing(isAlive)
        guard isAlive, !face.isHidden else {
            return
        }
        wiggling = Task { [weak self] in
            while !Task.isCancelled {
                self?.face.bug.wiggle()
                try? await Task.sleep(for: .seconds(1.6))
            }
        }
    }
}
#endif
