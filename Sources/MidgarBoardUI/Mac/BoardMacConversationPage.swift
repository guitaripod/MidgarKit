#if os(macOS)
import AppKit
import MidgarBoard
import MidgarUI

/// A conversation: what the person, the helper and Marcus wrote, what became of it, and the place to go on writing. It follows the conversation for as long as it is on screen.
final class BoardMacConversationPage: BoardMacPage {
    let id: UUID
    /// Goes on in a new conversation that begins with what this one could not take.
    var onStartedOver: ((UUID) -> Void)?
    /// The conversation is gone, here or on another device.
    var onGone: (() -> Void)?

    /// Whether the report was just sent from here, so its arrival is worth a flight.
    private var awaitsLanding: Bool
    private var items: [BoardItem] = []
    private var views: [BoardItem.ID: BoardMacView] = [:]
    private var hasAppeared = false
    /// Whether the conversation has been on the page as a whole, so that what comes from now on is new to the person.
    private var isRead = false
    private var followsNext = true
    private lazy var waiting = BoardMacText(.make("…", .title, theme.nsSecondaryLabel, theme: theme), theme: theme, isCentred: true)
    private lazy var unreadable = BoardMacText(.make(BoardStrings.cannotRead, .body, theme.nsSecondaryLabel, theme: theme), theme: theme, isCentred: true)
    private lazy var again = BoardMacFlow([BoardMacButton(BoardStrings.tryAgain, kind: .quiet, theme: theme) { [weak self] in
        guard let self else { return }
        model.unfollow(id)
        model.follow(id)
    }], theme: theme)

    private lazy var latest = BoardMacLatest(theme: theme) { [weak self] in self?.scrollToEnd(animated: true) }
    /// What came while the person read further up.
    private var missed = 0

    override var conversation: UUID? {
        id
    }

    override var keepsEnd: Bool {
        true
    }

    init(model: MidgarBoardModel, theme: MidgarTheme, id: UUID, isFresh: Bool) {
        self.id = id
        awaitsLanding = isFresh
        super.init(model: model, theme: theme)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.addSubview(latest)
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(updateLatest), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        refresh()
        model.observe(self) { [weak self] in self?.refresh() }
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        model.follow(id)
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        layOut()
        scrollToEnd(animated: false)
        hasAppeared = true
        composer.focus()
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        model.unfollow(id)
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        if !hasAppeared {
            scrollToEnd(animated: false)
        }
    }

    override func send(_ draft: MidgarBoardDraft) {
        guard model.send(draft, in: id, through: .answer) != nil else {
            return
        }
        followsNext = true
        composer.show(MidgarBoardDraft())
        composer.answers(nil)
    }

    override func draftChanged(_ draft: MidgarBoardDraft) {
        composer.answers(draft.replyTo.flatMap { model.conversation(id)?.quote(of: $0) })
    }

    override func composerDropsQuote(_ composer: BoardMacComposer) {
        answer(nil)
    }

    /// Begins an answer to a message, or drops the one that was begun.
    private func answer(_ seq: Int?) {
        var draft = composer.draft
        draft.replyTo = seq
        set(draft)
    }

    /// Offers the way down once the end is well out of sight, and forgets what was missed when the person is there.
    @objc private func updateLatest() {
        if isAtEnd {
            missed = 0
        }
        latest.count = missed
        latest.show(hasAppeared && !isAtEnd && (missed > 0 || end - scroll.contentView.bounds.minY > 160))
        let floor = composer.isHidden ? view.bounds.height : composer.frame.minY
        let edge = BoardMacDirection.isMirrored ? composer.frame.minX + 4 : composer.frame.maxX - BoardMacLatest.side - 4
        latest.frame = CGRect(x: edge, y: floor - BoardMacLatest.side - 14, width: BoardMacLatest.side, height: BoardMacLatest.side + 6)
    }
}

// MARK: - Keeping up with the conversation

private extension BoardMacConversationPage {
    func refresh() {
        guard let conversation = model.conversation(id) else {
            onGone?()
            return
        }
        let new = BoardItem.items(for: conversation.rows)
        takesWords = !model.isBlocked && !conversation.isClosedToWords
        composer.ask(BoardVoice.prompt(in: conversation))
        if let replyTo = composer.draft.replyTo, conversation.isComplete {
            let quote = conversation.quote(of: replyTo)
            quote == nil ? answer(nil) : composer.answers(quote)
        }
        guard !new.isEmpty || conversation.isComplete else {
            pile.show(model.readingTrouble(of: id) == nil ? [(waiting, 0)] : [(unreadable, 0), (again, 12)])
            layOut()
            return
        }
        show(new)
        isRead = isRead || conversation.isComplete
    }

    /// Brings the rows on screen up to the new ones: those that stay are changed in place, so nothing blinks; the new ones come in from below. A conversation that was only now read from the board is there all at once.
    func show(_ new: [BoardItem]) {
        guard new != items else {
            return
        }
        let wasAtEnd = isAtEnd || !hasAppeared || followsNext
        let news = BoardItem.news(in: new, since: items)
        let known = Set(items.map(\.id))
        let startsUnseen = new.contains { $0.id == .row(.unseen) } && !known.contains(.row(.unseen))
        var entered: [(item: BoardItem, view: BoardMacView)] = []
        let pieces = new.map { item -> (view: BoardMacView, gap: CGFloat) in
            let view = views[item.id] ?? {
                let view = makeView(for: item)
                entered.append((item, view))
                return view
            }()
            update(view, with: item)
            return (view, points(item.gap))
        }
        views = Dictionary(zip(new.map(\.id), pieces.map(\.view))) { _, last in last }
        items = new
        pile.show(pieces)
        layOut()
        defer { updateLatest() }
        guard hasAppeared else {
            scrollToEnd(animated: false)
            return
        }
        if wasAtEnd {
            scrollToEnd(animated: isRead && !startsUnseen)
            if startsUnseen, let divider = views[.row(.unseen)] {
                self.show(divider, animated: false)
            }
        } else if isRead {
            missed += new.count { !known.contains($0.id) && $0.isAnswer }
        }
        followsNext = false
        guard isRead else {
            entered.forEach { BoardMacMotion.enter($0.view) }
            return
        }
        bringIn(entered)
        speak(news)
    }

    func points(_ gap: BoardItem.Gap) -> CGFloat {
        switch gap {
        case .run: 3
        case .row: 14
        case .day: 20
        }
    }

    func makeView(for item: BoardItem) -> BoardMacView {
        switch (item.id, item.content) {
        case (_, .day): BoardMacText(.make("", .footnote, theme.nsSecondaryLabel, theme: theme), theme: theme, isCentred: true, isHeading: true)
        case (.row(let row), .bubble): BoardMacBubble(id: row, theme: theme, delegate: self)
        case (_, .notice): BoardMacNotice(theme: theme, delegate: self)
        case (_, .consent): BoardMacConsent(theme: theme, delegate: self)
        case (_, .writing): BoardMacWriting(.helper, theme: theme)
        case (_, .marcusWriting): BoardMacWriting(.marcus, theme: theme)
        case (_, .unseen): BoardMacUnseen(theme: theme)
        default: BoardMacAnswers(theme: theme, delegate: self)
        }
    }

    func update(_ view: BoardMacView, with item: BoardItem) {
        switch item.content {
        case .bubble(let bubble, let place): (view as? BoardMacBubble)?.show(bubble, at: place)
        case .notice(let notice, let date): (view as? BoardMacNotice)?.show(notice, at: date)
        case .choices(let choices): (view as? BoardMacAnswers)?.show(choices)
        case .verdict: (view as? BoardMacAnswers)?.showVerdict()
        case .day(let day): (view as? BoardMacText)?.text = day
        case .consent, .writing, .marcusWriting, .unseen: break
        }
    }

    /// Lets the new rows come in one after another. When the ladybug brings the report, what follows waits until it is down.
    func bringIn(_ entered: [(item: BoardItem, view: BoardMacView)]) {
        let landing = awaitsLanding ? entered.firstIndex { $0.item.id == .row(.received) } : nil
        for (index, entry) in entered.enumerated() {
            let isLater = landing.map { index > $0 } ?? false
            BoardMacMotion.enter(entry.view, after: Double(min(index, 5)) * 0.08 + (isLater && !BoardMacMotion.isReduced ? BoardRoute.flightDuration * BoardRoute.touchdown : 0))
        }
        if let landing, let notice = entered[landing].view as? BoardMacNotice {
            awaitsLanding = false
            land(on: notice)
        }
    }

    /// Lets the ladybug fly from the send button to the line that says the report arrived.
    func land(on notice: BoardMacNotice) {
        guard let mark = notice.mark, !BoardMacMotion.isReduced, view.window != nil else {
            return
        }
        let place = resting(CGPoint(x: mark.frame.midX, y: mark.frame.midY), of: notice)
        let start = view.convert(composer.takeoff, from: composer)
        let sky = BoardMacStage()
        sky.frame = view.bounds
        view.addSubview(sky)
        let flyer = BoardLadybug()
        let holder = CALayer()
        holder.bounds = CGRect(x: 0, y: 0, width: 40, height: 40)
        holder.addSublayer(flyer.layer)
        flyer.fit(holder.bounds)
        flyer.paint(isDark: sky.isDark)
        let landing = mark.frame.width / 40
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        holder.position = place
        holder.transform = CATransform3DMakeScale(landing, landing, 1)
        sky.layer?.addSublayer(holder)
        CATransaction.commit()
        mark.alphaValue = 0
        flyer.setFlying(true)
        holder.add(BoardRoute.flight(from: start, to: place, landing: landing).animation(duration: BoardRoute.flightDuration), forKey: "flight")
        Task {
            try? await Task.sleep(for: .seconds(BoardRoute.flightDuration * BoardRoute.touchdown))
            flyer.setFlying(false)
            try? await Task.sleep(for: .seconds(BoardRoute.flightDuration * (1 - BoardRoute.touchdown)))
            mark.alphaValue = 1
            sky.removeFromSuperview()
        }
    }
}

// MARK: - What a row asks for

/// Most of what a row asks for makes the button go away that was pressed. The keyboard then goes on in the field.
extension BoardMacConversationPage: BoardMacRowDelegate {
    var rowsLeadOut: Bool {
        model.leadsOut
    }

    func rowOpens(_ picture: MidgarBoardPicture, among pictures: [MidgarBoardPicture]) {
        open(picture, among: pictures, in: id)
    }

    func rowThumbnail(of picture: MidgarBoardPicture) async -> NSImage? {
        guard let data = await model.picture(picture.id, in: id) else {
            return nil
        }
        return await BoardThumbnail.make(data, points: 220, scale: view.window?.backingScaleFactor ?? 2)
    }

    func rowRetries(_ letter: UUID) {
        model.retry(letter)
        goOnWriting()
    }

    func rowStartsOver(_ letter: UUID) {
        model.startOver(with: letter).map { onStartedOver?($0) }
    }

    func rowWithdraws(_ letter: UUID) {
        model.withdraw(letter)
        goOnWriting()
    }

    /// Sends an answer of one click. What the person had begun to write stays in the field.
    func rowAnswers(_ choice: String) {
        followsNext = model.send(MidgarBoardDraft(text: choice), in: id, through: .answer) != nil
        model.keep(composer.draft, in: id)
        goOnWriting()
    }

    func rowLetsHelper(_ isOn: Bool) {
        followsNext = true
        model.setHelper(isOn, in: id)
        goOnWriting()
    }

    func rowSettles(_ outcome: MidgarBoardOutcome) {
        let answers = views[.row(.verdict)] as? BoardMacAnswers
        answers?.isEnabled = false
        followsNext = true
        Task { [weak self, model, id] in
            let arrived = await model.settle(id, outcome)
            answers?.isEnabled = true
            guard arrived else {
                self?.followsNext = false
                self?.say(BoardStrings.didNotGetThrough)
                return
            }
            self?.goOnWriting()
        }
    }

    func rowChangedHeight() {
        layOut()
    }

    var rowsTakeReactions: Bool {
        model.configuration.audience == .everyone && !model.isBlocked
    }

    func rowReacts(_ reaction: MidgarBoardReaction?, to seq: Int) {
        model.react(reaction, to: seq, in: id)
    }

    func rowReplies(to seq: Int) {
        guard takesWords else {
            return
        }
        var draft = composer.draft
        draft.replyTo = seq
        set(draft)
        composer.focus()
    }

    func rowShows(_ seq: Int) {
        guard let item = items.first(where: { $0.seq == seq }), let row = views[item.id] else {
            return
        }
        show(row, inMiddle: true, animated: true)
        (row as? BoardMacBubble)?.glow()
    }

    func rowSays(_ words: String) {
        speak(words)
    }

    private func goOnWriting() {
        if takesWords {
            composer.focus()
        }
    }
}
#endif
