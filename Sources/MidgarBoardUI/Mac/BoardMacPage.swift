#if os(macOS)
import AppKit
import MidgarBoard
import MidgarUI

/// A page of the board on the Mac: what there is to read scrolls, and the place to write stays under it. Both pages write the same way, so everything about words and pictures is here.
@MainActor
class BoardMacPage: NSViewController {
    static let widest: CGFloat = 600

    let model: MidgarBoardModel
    let theme: MidgarTheme
    let pile: BoardMacPile
    let composer: BoardMacComposer
    let scroll = NSScrollView()
    private let ground: BoardMacGround
    private let paper: BoardMacView
    private let shore: BoardMacShore
    private var hint: BoardMacHint?
    private var hinting: Task<Void, Never>?
    private var laidOut = CGSize.zero

    /// The conversation the words belong to; nil begins a new one.
    var conversation: UUID? {
        nil
    }

    /// Whether the page stays at its end while it grows, as a conversation does.
    var keepsEnd: Bool {
        false
    }

    /// Whether the person can write here right now.
    var takesWords = true {
        didSet {
            guard takesWords != oldValue else {
                return
            }
            composer.isHidden = !takesWords
            shore.isHidden = !takesWords
            layOut()
        }
    }

    init(model: MidgarBoardModel, theme: MidgarTheme) {
        self.model = model
        self.theme = theme
        pile = BoardMacPile(theme: theme)
        composer = BoardMacComposer(theme: theme, takesPictures: model.configuration.audience == .everyone)
        ground = BoardMacGround(theme.nsBackground, radius: 0, theme: theme)
        paper = BoardMacView(theme: theme)
        shore = BoardMacShore(theme.nsBackground)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func loadView() {
        let root = BoardMacPageView(theme: theme)
        root.page = self
        if composer.takesPictures {
            root.registerForDraggedTypes(BoardMacPictures.types)
        }
        paper.addSubview(pile)
        scroll.documentView = paper
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.automaticallyAdjustsContentInsets = false
        composer.delegate = self
        [ground, scroll, shore, composer].forEach(root.addSubview)
        view = root
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        Task { [weak self] in
            await self?.model.ready()
            self?.takeUpDraft()
        }
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        if view.bounds.size != laidOut {
            layOut()
        }
    }

    /// Sends what is written. The pages differ in what they do then.
    func send(_ draft: MidgarBoardDraft) {}

    /// Runs whenever the draft changed.
    func draftChanged(_ draft: MidgarBoardDraft) {}

    /// Puts the words of the last visit back into the field.
    func takeUpDraft() {
        guard composer.draft.isEmpty else {
            return
        }
        set(model.draft(in: conversation))
    }

    func set(_ draft: MidgarBoardDraft) {
        composer.show(draft)
        draftChanged(draft)
        model.keep(draft, in: conversation)
    }

    /// Asks before a conversation is deleted, which cannot be undone.
    func confirmDeletion(then delete: @escaping @MainActor () -> Void) {
        guard let window = view.window else {
            return
        }
        let alert = NSAlert()
        alert.messageText = BoardStrings.deleteQuestion
        alert.informativeText = BoardStrings.deleteConsequence
        alert.addButton(withTitle: BoardStrings.delete).hasDestructiveAction = true
        alert.addButton(withTitle: BoardStrings.cancel)
        alert.beginSheetModal(for: window) { answer in
            if answer == .alertFirstButtonReturn {
                delete()
            }
        }
    }
}

// MARK: - Layout

extension BoardMacPage {
    /// Lays the whole page out for its size and what is in it now.
    func layOut() {
        let size = view.bounds.size
        guard size.width > 0, size.height > 0 else {
            return
        }
        let stays = keepsEnd && isAtEnd
        let spot = keepsEnd && !stays ? whatIsSeen : nil
        laidOut = size
        let top = view.safeAreaInsets.top
        ground.frame = view.bounds
        scroll.frame = view.bounds
        let column = min(Self.widest, size.width - 36)
        let tall = composer.isHidden ? 0 : composer.fit(min(Self.widest + 12, size.width - 24))
        let wide = min(Self.widest + 12, size.width - 24)
        composer.frame = CGRect(x: ((size.width - wide) / 2).rounded(), y: size.height - tall - 12, width: wide, height: tall)
        let covered = composer.isHidden ? 16 : tall + 26
        shore.frame = CGRect(x: 0, y: size.height - covered - 14, width: size.width - 14, height: covered + 14)
        scroll.contentInsets = NSEdgeInsets(top: top, left: 0, bottom: covered, right: 0)
        scroll.scrollerInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
        let height = pile.fit(column)
        pile.frame = CGRect(x: ((size.width - column) / 2).rounded(), y: 10, width: column, height: height)
        paper.frame = CGRect(x: 0, y: 0, width: size.width, height: height + 14)
        placeHint()
        if stays {
            scrollToEnd(animated: false)
        }
        spot.map(resume)
    }

    /// The first piece under the bar, for a conversation that stays there while the page gets another size.
    private var whatIsSeen: BoardSpot<NSView>? {
        let rows = pile.pieces.lazy.map { (row: $0.view as NSView, frame: $0.view.frame) }
        return BoardSpot(in: rows, edge: scroll.contentView.bounds.minY + scroll.contentInsets.top - pile.frame.minY)
    }

    private func resume(at spot: BoardSpot<NSView>) {
        let place = spot.edge(at: spot.row.frame) + pile.frame.minY - scroll.contentInsets.top
        guard abs(place - scroll.contentView.bounds.minY) > 0.5 else {
            return
        }
        scroll.contentView.scroll(to: CGPoint(x: 0, y: min(end, max(-scroll.contentInsets.top, place))))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    var end: CGFloat {
        max(-scroll.contentInsets.top, paper.frame.height + scroll.contentInsets.bottom - scroll.bounds.height)
    }

    var isAtEnd: Bool {
        scroll.contentView.bounds.origin.y >= end - 40
    }

    func scrollToEnd(animated: Bool) {
        go(to: end, animated: animated)
    }

    /// Scrolls so that a piece stands at the top of the page, or as near to that as the page goes.
    func show(_ piece: NSView, inMiddle: Bool = false, animated: Bool) {
        let frame = paper.convert(piece.bounds, from: piece)
        let room = scroll.bounds.height - scroll.contentInsets.top - scroll.contentInsets.bottom
        let place = frame.minY - scroll.contentInsets.top - (inMiddle ? max(8, (room - frame.height) / 2) : 8)
        go(to: min(end, max(-scroll.contentInsets.top, place)), animated: animated)
    }

    private func go(to y: CGFloat, animated: Bool) {
        let place = CGPoint(x: 0, y: y)
        guard animated, !BoardMacMotion.isReduced else {
            scroll.contentView.scroll(to: place)
            scroll.reflectScrolledClipView(scroll.contentView)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            scroll.contentView.animator().setBoundsOrigin(place)
        }
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    /// Where a point of a piece will be on the page once it is scrolled to its end.
    func resting(_ point: CGPoint, of piece: NSView) -> CGPoint {
        let place = paper.convert(point, from: piece)
        return CGPoint(x: place.x, y: place.y - end)
    }

    /// Says something short over the composer that needs no answer.
    func say(_ message: String) {
        hinting?.cancel()
        hint?.removeFromSuperview()
        let hint = BoardMacHint(message, theme: theme)
        self.hint = hint
        view.addSubview(hint)
        placeHint()
        BoardMacMotion.enter(hint)
        speak(message)
        hinting = Task { [weak hint] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else {
                return
            }
            hint?.removeFromSuperview()
        }
    }

    private func placeHint() {
        guard let hint, hint.superview != nil else {
            return
        }
        let size = hint.size(in: view.bounds.width - 60)
        let floor = composer.isHidden ? view.bounds.height : composer.frame.minY
        hint.frame = CGRect(x: ((view.bounds.width - size.width) / 2).rounded(), y: floor - size.height - 12, width: size.width, height: size.height)
    }

    /// Has a screen reader read something out.
    func speak(_ words: String) {
        guard !words.isEmpty, let window = view.window else {
            return
        }
        NSAccessibility.post(element: window, notification: .announcementRequested, userInfo: [.announcement: words, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }
}

/// A few words over the page that go away by themselves.
final class BoardMacHint: BoardMacView {
    private let ground: BoardMacGround
    private let words: BoardMacLabel

    init(_ message: String, theme: MidgarTheme) {
        ground = BoardMacGround(theme.nsSurface, radius: 14, theme: theme, isRaised: true)
        words = .make(message, .subheadline, theme.nsLabel, theme: theme)
        super.init(theme: theme)
        [ground, words].forEach(addSubview)
    }

    func size(in width: CGFloat) -> CGSize {
        let size = words.size(in: width - 28)
        words.frame = CGRect(x: 14, y: 7, width: size.width, height: size.height)
        ground.frame = CGRect(x: 0, y: 0, width: size.width + 28, height: size.height + 14)
        return ground.frame.size
    }
}

// MARK: - Writing

extension BoardMacPage: BoardMacComposerDelegate {
    func composer(_ composer: BoardMacComposer, changed draft: MidgarBoardDraft) {
        draftChanged(draft)
        model.keep(draft, in: conversation)
    }

    func composerChangedHeight(_ composer: BoardMacComposer) {
        layOut()
    }

    /// Words that begin a report answer nothing.
    @objc func composerDropsQuote(_ composer: BoardMacComposer) {}

    func composerSends(_ composer: BoardMacComposer) {
        send(composer.draft)
    }

    func composerChoosesFiles(_ composer: BoardMacComposer) {
        guard let window = view.window, let room = room() else {
            return
        }
        Task {
            let files = await BoardMacPictures.choose(for: window)
            await take(count: min(room, files.count)) { await BoardMacPictures.read(Array(files.prefix(room))) }
        }
    }

    func composerPastesPictures(_ composer: BoardMacComposer) {
        take(from: .general)
    }

    func composer(_ composer: BoardMacComposer, removes picture: MidgarBoardPicture) {
        model.drop(picture)
        draftChanged(composer.draft)
        model.keep(composer.draft, in: conversation)
    }

    func composer(_ composer: BoardMacComposer, thumbnailOf picture: MidgarBoardPicture) async -> NSImage? {
        guard let data = await model.picture(picture.id, in: conversation ?? picture.id) else {
            return nil
        }
        return await BoardThumbnail.make(data, points: 160, scale: view.window?.backingScaleFactor ?? 2)
    }

    func composer(_ composer: BoardMacComposer, opens picture: MidgarBoardPicture) {
        open(picture, among: composer.draft.pictures, in: conversation ?? picture.id)
    }

    /// Shows a picture large, in a window of its own.
    func open(_ picture: MidgarBoardPicture, among pictures: [MidgarBoardPicture], in conversation: UUID) {
        let number = (pictures.firstIndex(of: picture) ?? 0) + 1
        Task {
            guard let data = await model.picture(picture.id, in: conversation), let image = NSImage(data: data) else {
                return
            }
            BoardMacPictureWindow.show(image, pixels: CGSize(width: picture.width, height: picture.height), title: BoardStrings.picture(number, of: pictures.count), over: view.window)
        }
    }

    /// Takes the pictures from the clipboard or a drag into the message being written.
    @discardableResult
    func take(from board: NSPasteboard) -> Bool {
        guard takesWords, composer.takesPictures, let room = room() else {
            return false
        }
        let pictures = BoardMacPictures(on: board, limit: room)
        guard pictures.count > 0 else {
            return false
        }
        Task {
            await take(count: pictures.count) { await pictures.load() }
        }
        return true
    }

    /// Takes one picture, such as one the app hands over.
    func take(_ picture: Data) async {
        await take(count: 1) { [picture] }
    }

    private func take(count: Int, _ load: @MainActor () async -> [Data]) async {
        guard count > 0 else {
            return
        }
        composer.arriving += count
        let found = await load()
        var added: [MidgarBoardPicture] = []
        for data in found.prefix(count) {
            await model.add(data).map { added.append($0) }
        }
        composer.arriving -= count
        if added.count < count {
            say(BoardStrings.unreadablePicture)
        }
        guard !added.isEmpty else {
            return
        }
        var draft = composer.draft
        draft.pictures += added
        set(draft)
        composer.focus()
    }

    /// How many more pictures this message takes, or nil after saying why it takes none.
    private func room() -> Int? {
        switch model.room(in: composer.draft, arriving: composer.arriving, conversation: conversation) {
        case .takes(let count):
            return count
        case .full(let reason):
            say(reason)
            return nil
        }
    }
}

/// The page's own view, which takes pictures dragged onto any part of it.
final class BoardMacPageView: BoardMacView {
    weak var page: BoardMacPage?
    private lazy var frameOfDrop = BoardMacDropFrame(theme: theme)

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        guard let page, page.takesWords, page.composer.takesPictures else {
            return []
        }
        frameOfDrop.frame = bounds.insetBy(dx: 6, dy: 6)
        addSubview(frameOfDrop)
        return .copy
    }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        frameOfDrop.removeFromSuperview()
    }

    override func draggingEnded(_ sender: any NSDraggingInfo) {
        frameOfDrop.removeFromSuperview()
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        page?.take(from: sender.draggingPasteboard) ?? false
    }
}

/// A frame around the page while a picture is held over it.
final class BoardMacDropFrame: BoardMacView {
    override var wantsUpdateLayer: Bool {
        true
    }

    override func updateLayer() {
        layer?.borderColor = theme.nsAccent.cgColor
        layer?.borderWidth = 3
        layer?.cornerRadius = 10
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}
#endif
