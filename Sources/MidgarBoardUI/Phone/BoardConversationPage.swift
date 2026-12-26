#if os(iOS) || os(visionOS)
import MidgarBoard
import MidgarCore
import MidgarUI
import UIKit

/// A conversation: what the person, the helper and Marcus wrote, what became of it, and the place to go on writing. It follows the conversation for as long as it is on screen.
final class BoardConversationPage: BoardPage {
    let id: UUID
    /// Shows what went along with the report.
    var onFacts: ((BoardFactsSubject) -> Void)?
    /// Goes on in a new conversation that begins with what this one could not take.
    var onStartedOver: ((UUID) -> Void)?
    /// The conversation is gone, here or on another device.
    var onGone: (() -> Void)?

    /// What the person looks at while the page gets another size.
    private enum Hold {
        case end
        case spot(BoardSpot<UIView>)
    }

    /// Whether the report was just sent from here.
    private let isFresh: Bool
    /// Whether its arrival is still to come, which is worth a flight.
    private lazy var awaitsLanding = isFresh
    private var reach = BoardReach()
    private let pile = BoardPile()
    private var views: [BoardItem.ID: UIView] = [:]
    private var hasAppeared = false
    /// Whether the conversation has been on the page as a whole, so that what comes from now on is new to the person.
    private var isRead = false
    private var followsNext = true
    private(set) lazy var pace = BoardPace(scroll) { [weak self] in self?.reachBack() ?? false }
    private var isFilling = false
    private var laidOut = CGSize.zero
    private var hold: Hold?
    private let spinner = UIActivityIndicatorView(style: .medium)
    private lazy var unreadable = makeUnreadable()
    private lazy var latest = BoardLatestButton(theme: theme) { [weak self] in self?.goToLatest() }
    private var gestures: BoardGestures?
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
        self.isFresh = isFresh
        super.init(model: model, theme: theme)
        title = BoardStrings.yourReport
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        content.addArrangedSubview(pile)
        content.addArrangedSubview(spinner)
        content.addArrangedSubview(unreadable)
        scroll.delegate = self
        placeLatest()
        gestures = BoardGestures(scroll: scroll, pile: pile, tint: theme.uiAccent, onReply: { $0.reply() }, onHeart: { $0.heart() })
        scroll.onLayout = { [weak self] in self?.stay() }
        pile.onLayout = { [weak self] in self?.stay() }
        refresh()
        model.observe(self) { [weak self] in self?.refresh() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        model.follow(id)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if isFresh, !hasAppeared {
            readSent()
        }
        hasAppeared = true
        keepPastReady()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        pace.stop()
        model.unfollow(id)
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if previous?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            holdOn()
        }
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        if view.bounds.size != laidOut {
            holdOn()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        laidOut = view.bounds.size
        guard hasAppeared else {
            fill()
            scrollToEnd(animated: false)
            return
        }
        keepPastReady()
    }

    override func send(_ draft: MidgarBoardDraft) {
        guard model.send(draft, in: id, through: .answer) != nil else {
            return
        }
        MidgarHaptics.shared.play(.impact(.light))
        followsNext = true
        composer.show(MidgarBoardDraft())
        composer.answers(nil)
    }

    override func draftChanged(_ draft: MidgarBoardDraft) {
        composer.answers(draft.replyTo.flatMap { model.conversation(id)?.quote(of: $0) })
    }

    override func composerDropsQuote(_ composer: BoardComposer) {
        answer(nil)
    }
}

// MARK: - Keeping up with the conversation

private extension BoardConversationPage {
    func refresh() {
        guard let conversation = model.conversation(id) else {
            onGone?()
            return
        }
        let new = BoardItem.items(for: conversation.rows)
        let isWaiting = new.isEmpty && !conversation.isComplete
        let trouble = model.readingTrouble(of: id)
        unreadable.isHidden = !isWaiting || trouble == nil
        spinner.isHidden = !isWaiting || trouble != nil
        isWaiting && trouble == nil ? spinner.startAnimating() : spinner.stopAnimating()
        takesWords = !model.isBlocked && !conversation.isClosedToWords
        composer.ask(BoardVoice.prompt(in: conversation))
        updateMenu(conversation)
        if let replyTo = composer.draft.replyTo, conversation.isComplete {
            let quote = conversation.quote(of: replyTo)
            quote == nil ? answer(nil) : composer.answers(quote)
        }
        show(new)
        isRead = isRead || conversation.isComplete
    }

    /// Brings the rows on screen up to the new ones: those that stay are changed in place, so nothing blinks and a screen reader keeps its spot; the new ones come in from below. A conversation that was only now read from the board is there all at once.
    func show(_ new: [BoardItem]) {
        guard new != reach.items else {
            return
        }
        let focused = BoardFocus.place(in: views)
        letGo()
        let wasAtEnd = isAtEnd || !hasAppeared || followsNext
        let news = BoardItem.news(in: new, since: reach.items)
        let known = Set(reach.items.map(\.id))
        let startsUnseen = new.contains { $0.id == .row(.unseen) } && !known.contains(.row(.unseen))
        reach.take(new)
        let staying = Set(reach.shown.map(\.id))
        views = views.filter { staying.contains($0.key) }
        let entered = build()
        guard view.window != nil else {
            return
        }
        view.layoutIfNeeded()
        fill()
        guard hasAppeared else {
            startsUnseen ? showUnseen(animated: false) : scrollToEnd(animated: false)
            return
        }
        if wasAtEnd {
            startsUnseen ? showUnseen(animated: isRead) : scrollToEnd(animated: isRead)
        } else if isRead {
            missed += new.count { !known.contains($0.id) && $0.isAnswer }
        }
        followsNext = false
        keepPastReady()
        updateLatest()
        guard isRead else {
            entered.forEach { BoardMotion.enter($0.view) }
            BoardFocus.move(to: nil)
            return
        }
        bringIn(entered)
        guard let focused, !staying.contains(focused) else {
            BoardFocus.say(news)
            return
        }
        BoardFocus.move(to: entered.first { !$0.item.isDay }?.view ?? reach.shown.last.flatMap { views[$0.id] })
    }

    /// Gives every item that is on the page its view, in its place, and tells which ones are new.
    func build() -> [(item: BoardItem, view: UIView)] {
        let known = Set(views.keys)
        let rows = reach.shown.map { (item: $0, row: row(for: $0)) }
        pile.show(rows.map(\.row))
        return rows.filter { !known.contains($0.item.id) }.map { ($0.item, $0.row.view) }
    }

    /// An item as it is now, in the same view for as long as it is on the page.
    func row(for item: BoardItem) -> BoardPile.Row {
        let view = views[item.id] ?? makeView(for: item)
        views[item.id] = view
        update(view, with: item)
        return (view, points(item.gap))
    }

    func points(_ gap: BoardItem.Gap) -> CGFloat {
        switch gap {
        case .run: 3
        case .row: 16
        case .day: 24
        }
    }

    func makeView(for item: BoardItem) -> UIView {
        switch (item.id, item.content) {
        case (_, .day): BoardDayView(theme: theme)
        case (.row(let row), .bubble): BoardBubbleView(id: row, theme: theme, delegate: self)
        case (_, .notice): BoardNoticeView(theme: theme, delegate: self)
        case (_, .consent): BoardConsentCard(theme: theme, delegate: self)
        case (_, .writing): BoardWritingView(.helper, theme: theme)
        case (_, .marcusWriting): BoardWritingView(.marcus, theme: theme)
        case (_, .unseen): BoardUnseenView(theme: theme)
        default: BoardAnswersView(theme: theme, delegate: self)
        }
    }

    func update(_ view: UIView, with item: BoardItem) {
        switch item.content {
        case .bubble(let bubble, let place): (view as? BoardBubbleView)?.show(bubble, at: place)
        case .notice(let notice, let date): (view as? BoardNoticeView)?.show(notice, at: date)
        case .choices(let choices): (view as? BoardAnswersView)?.show(choices)
        case .verdict: (view as? BoardAnswersView)?.showVerdict()
        case .day(let day): (view as? BoardDayView)?.show(day)
        case .consent, .writing, .marcusWriting, .unseen: break
        }
    }

    /// Lets the new rows come in one after another. When the ladybug brings the report, what follows waits until it is down.
    func bringIn(_ entered: [(item: BoardItem, view: UIView)]) {
        let landing = awaitsLanding ? entered.firstIndex { $0.item.id == .row(.received) } : nil
        for (index, entry) in entered.enumerated() {
            let isLater = landing.map { index > $0 } ?? false
            BoardMotion.enter(entry.view, after: Double(min(index, 5)) * 0.08 + (isLater && !BoardMotion.isReduced ? BoardRoute.flightDuration * BoardRoute.touchdown : 0))
        }
        if let landing, let notice = entered[landing].view as? BoardNoticeView {
            awaitsLanding = false
            land(on: notice)
        }
    }

    /// Begins with what was just sent when somebody has the new page read to them. That says whether it is on its way, and what came of it is right behind it.
    func readSent() {
        let sent = reach.shown.last { item in
            if case .bubble(let bubble, _) = item.content { bubble.author == .person } else { false }
        }
        BoardFocus.move(to: sent.flatMap { views[$0.id] }, on: .screenChanged)
    }

    func makeUnreadable() -> UIView {
        let words = UILabel.board(BoardStrings.cannotRead, .body, theme.uiSecondaryLabel, theme: theme)
        words.textAlignment = .center
        let again = BoardButton(BoardStrings.tryAgain, kind: .quiet, theme: theme) { [weak self] in
            guard let self else { return }
            model.unfollow(id)
            model.follow(id)
        }
        return UIStackView.board(.vertical, spacing: 14, alignment: .center, [words, again])
    }
}

// MARK: - Going somewhere in the conversation

private extension BoardConversationPage {
    func placeLatest() {
        latest.translatesAutoresizingMaskIntoConstraints = false
        view.insertSubview(latest, belowSubview: composer)
        NSLayoutConstraint.activate([
            latest.trailingAnchor.constraint(equalTo: composer.trailingAnchor, constant: -4),
            latest.bottomAnchor.constraint(equalTo: composer.topAnchor, constant: -10)
        ])
    }

    func goToLatest() {
        MidgarHaptics.shared.play(.selection)
        scrollToEnd(animated: true)
    }

    /// Offers the way down once the end is well out of sight, and forgets what was missed when the person is there.
    func updateLatest() {
        if isAtEnd {
            missed = 0
        }
        latest.count = missed
        latest.show(!isAtEnd && (missed > 0 || end - scroll.contentOffset.y > 160))
    }

    /// Opens on the first message the person has not read, when there is more new than fits on the screen.
    func showUnseen(animated: Bool) {
        bringOntoPage(.row(.unseen))
        guard let divider = views[.row(.unseen)] else {
            return scrollToEnd(animated: animated)
        }
        let top = divider.convert(divider.bounds, to: scroll).minY - scroll.adjustedContentInset.top - 8
        scroll.setContentOffset(CGPoint(x: 0, y: max(-scroll.adjustedContentInset.top, min(end, top))), animated: animated && !UIAccessibility.isReduceMotionEnabled)
    }

    /// Takes in older items until one of them is on the page.
    func bringOntoPage(_ id: BoardItem.ID) {
        guard reach.items.contains(where: { $0.id == id }) else {
            return
        }
        while !reach.shown.contains(where: { $0.id == id }), reach.hasOlder {
            goBack()
        }
        view.layoutIfNeeded()
    }

    /// Begins an answer to a message, or drops the one that was begun.
    func answer(_ seq: Int?) {
        var draft = composer.draft
        draft.replyTo = seq
        set(draft)
    }
}

// MARK: - Going back in the conversation

extension BoardConversationPage: UIScrollViewDelegate {
    /// How much of the page is above what the person sees, which is also where on the page that begins.
    private var above: CGFloat {
        scroll.contentOffset.y + scroll.adjustedContentInset.top
    }

    /// Whether older items are missing from the two screens of them that are kept ready above what the person sees.
    private var needsPast: Bool {
        reach.hasOlder && above < scroll.bounds.height * 2
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        keepPastReady()
        updateLatest()
    }

    /// Begins to take in older items, one a frame, if the person could soon come to the oldest one on the page.
    private func keepPastReady() {
        if hasAppeared, needsPast {
            pace.run()
        }
    }

    /// Takes in older items: one, or a few at once when the person is so quick that the oldest one is about to come into sight. Tells whether there is more to do.
    private func reachBack() -> Bool {
        guard hold == nil else {
            return true
        }
        let isLate = scroll.isDragging || scroll.isDecelerating ? above < scroll.bounds.height / 2 : false
        for _ in 0..<(isLate ? 3 : 1) where needsPast {
            goBack()
        }
        return needsPast
    }

    /// Takes in as many older items at once as a page needs that is not yet full, and stays at its end.
    private func fill() {
        guard !isFilling, isRoomy else {
            return
        }
        isFilling = true
        while isRoomy {
            goBack()
        }
        isFilling = false
        scrollToEnd(animated: false)
    }

    /// Whether the page has room for older items below its bars.
    private var isRoomy: Bool {
        let room = scroll.bounds.height - scroll.adjustedContentInset.top - scroll.adjustedContentInset.bottom
        return reach.hasOlder && scroll.contentSize.height < room
    }

    /// Takes in one older item above the others.
    private func goBack() {
        guard let item = reach.goBack() else {
            return
        }
        holdingStill {
            pile.lead(with: row(for: item))
        }
    }

    /// Lets go of the many older items a person went back for, once they are at the end again.
    private func letGo() {
        guard hasAppeared, isAtEnd, reach.isTooLong else {
            return
        }
        holdingStill {
            reach.letGo()
            let staying = Set(reach.shown.map(\.id))
            views = views.filter { staying.contains($0.key) }
            _ = build()
        }
    }

    /// Changes what is above the screen while what is on it stays where it is.
    private func holdingStill(_ change: () -> Void) {
        let below = scroll.contentSize.height - scroll.contentOffset.y
        change()
        view.layoutIfNeeded()
        scroll.contentOffset.y = scroll.contentSize.height - below
    }
}

// MARK: - Staying where the person was

private extension BoardConversationPage {
    /// Keeps hold of what the person looks at while the letters grow or the page gets another size, until everything on it has its new place.
    func holdOn() {
        guard hasAppeared, hold == nil else {
            return
        }
        hold = whatIsSeen()
        view.setNeedsLayout()
        Task { [weak self] in
            self?.view.layoutIfNeeded()
            self?.hold = nil
        }
    }

    /// The end, or the first row under the bar.
    private func whatIsSeen() -> Hold {
        guard !isAtEnd else {
            return .end
        }
        let rows = pile.subviews.lazy.map { [scroll] row in (row: row, frame: row.convert(row.bounds, to: scroll)) }
        return BoardSpot(in: rows, edge: above).map(Hold.spot) ?? .end
    }

    /// Goes back to what the page holds on to. The rows and the page around them find their places in several steps, and this follows each of them.
    func stay() {
        switch hold {
        case .end:
            scrollToEnd(animated: false)
        case .spot(let spot) where spot.row.isDescendant(of: pile):
            let top = scroll.adjustedContentInset.top
            let place = min(end, max(-top, spot.edge(at: spot.row.convert(spot.row.bounds, to: scroll)) - top))
            if abs(scroll.contentOffset.y - place) > 0.5 {
                scroll.contentOffset.y = place
            }
        case .spot, nil:
            break
        }
    }
}

// MARK: - The ladybug brings the report

private extension BoardConversationPage {
    /// Where a mark will be once its notice came in and the page has scrolled to its end.
    func resting(_ mark: UIView, in notice: UIView) -> CGPoint {
        let moved = notice.transform
        notice.transform = .identity
        let place = mark.convert(CGPoint(x: mark.bounds.midX, y: mark.bounds.midY), to: scroll)
        notice.transform = moved
        return view.convert(CGPoint(x: place.x, y: place.y - (end - scroll.contentOffset.y)), from: scroll)
    }

    /// Lets the ladybug fly from the send button to the line that says the report arrived.
    func land(on notice: BoardNoticeView) {
        guard let mark = notice.mark, !BoardMotion.isReduced, view.window != nil else {
            MidgarHaptics.shared.play(.success)
            return
        }
        let place = resting(mark, in: notice)
        let start = view.convert(composer.takeoff, from: composer)
        let flyer = BoardLadybugView(side: 44)
        flyer.center = place
        view.addSubview(flyer)
        mark.alpha = 0
        flyer.layoutIfNeeded()
        flyer.bug.setFlying(true)
        CATransaction.begin()
        CATransaction.setCompletionBlock {
            flyer.removeFromSuperview()
            mark.alpha = 1
        }
        flyer.layer.add(BoardRoute.flight(from: start, to: place, landing: mark.bounds.width / 44).animation(duration: BoardRoute.flightDuration), forKey: "flight")
        flyer.layer.transform = CATransform3DMakeScale(mark.bounds.width / 44, mark.bounds.width / 44, 1)
        CATransaction.commit()
        Task {
            try? await Task.sleep(for: .seconds(BoardRoute.flightDuration * BoardRoute.touchdown))
            flyer.bug.setFlying(false)
            MidgarHaptics.shared.play(.success)
        }
    }
}

// MARK: - The menu

private extension BoardConversationPage {
    func updateMenu(_ conversation: MidgarBoardConversation) {
        var actions: [UIMenuElement] = []
        if let context = conversation.context, !BoardVoice.facts(context).isEmpty {
            actions.append(UIAction(title: BoardStrings.whatWentAlong, image: UIImage(systemName: "info.circle")) { [weak self] _ in self?.onFacts?(.sent(context)) })
        }
        let helper = model.helper
        if model.offersHelper {
            actions.append(UIAction(title: BoardStrings.letHelperAnswer, image: UIImage(systemName: "sparkles"), state: helper == .on ? .on : .off) { [weak self] _ in
                self?.letHelper(helper != .on)
            })
        }
        actions.append(UIAction(title: BoardStrings.deleteConversation, image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
            guard let self else { return }
            confirmDeletion { [weak self] in
                guard let self else { return }
                model.delete(id)
            }
        })
        let item = navigationItem.rightBarButtonItems?.first { $0.accessibilityIdentifier == "board.more" } ?? {
            let item = UIBarButtonItem(image: UIImage(systemName: "ellipsis"), menu: nil)
            item.accessibilityLabel = BoardStrings.more
            item.accessibilityIdentifier = "board.more"
            navigationItem.rightBarButtonItems = (navigationItem.rightBarButtonItems ?? []) + [item]
            return item
        }()
        item.menu = UIMenu(children: actions)
    }
}

// MARK: - What a row asks for

extension BoardConversationPage: BoardRowDelegate {
    var rowsLeadOut: Bool {
        model.leadsOut
    }

    var rowsTakeReactions: Bool {
        model.configuration.audience == .everyone && !model.isBlocked
    }

    func rowReacts(_ reaction: MidgarBoardReaction?, to seq: Int) {
        MidgarHaptics.shared.play(reaction == nil ? .selection : .impact(.light))
        model.react(reaction, to: seq, in: id)
    }

    func rowReplies(to seq: Int) {
        guard takesWords else {
            return
        }
        answer(seq)
        composer.focus()
    }

    func rowShows(_ seq: Int) {
        guard let item = reach.items.first(where: { $0.seq == seq }) else {
            return
        }
        bringOntoPage(item.id)
        guard let row = views[item.id] else {
            return
        }
        let frame = row.convert(row.bounds, to: scroll)
        let middle = frame.midY - (scroll.bounds.height - scroll.adjustedContentInset.bottom + scroll.adjustedContentInset.top) / 2
        let isMoved = !UIAccessibility.isReduceMotionEnabled
        scroll.setContentOffset(CGPoint(x: 0, y: max(-scroll.adjustedContentInset.top, min(end, middle))), animated: isMoved)
        Task {
            try? await Task.sleep(for: .milliseconds(isMoved ? 320 : 0))
            (row as? BoardBubbleView)?.glow()
        }
        BoardFocus.move(to: row)
    }

    func rowOpens(_ picture: MidgarBoardPicture, among pictures: [MidgarBoardPicture]) {
        open(picture, among: pictures, in: id)
    }

    func rowThumbnail(of picture: MidgarBoardPicture) async -> UIImage? {
        guard let data = await model.picture(picture.id, in: id) else {
            return nil
        }
        return await BoardThumbnail.make(data, points: 240, scale: traitCollection.displayScale)
    }

    func rowRetries(_ letter: UUID) {
        model.retry(letter)
    }

    func rowStartsOver(_ letter: UUID) {
        guard let new = model.startOver(with: letter) else {
            return
        }
        MidgarHaptics.shared.play(.impact(.light))
        onStartedOver?(new)
    }

    func rowWithdraws(_ letter: UUID) {
        model.withdraw(letter)
    }

    func rowOpens(_ url: URL) {
        if !MidgarLinkDoor.open(url) { UIApplication.shared.open(url) }
    }

    func rowGrew(_ row: UIView) {
        guard hasAppeared else {
            return
        }
        BoardMotion.settle { [view] in view?.layoutIfNeeded() }
        scroll.scrollRectToVisible(row.convert(row.bounds, to: scroll), animated: !UIAccessibility.isReduceMotionEnabled)
    }

    /// Sends an answer of one tap. What the person had begun to write stays in the field.
    func rowAnswers(_ choice: String) {
        MidgarHaptics.shared.play(.impact(.light))
        followsNext = model.send(MidgarBoardDraft(text: choice), in: id, through: .answer) != nil
        model.keep(composer.draft, in: id)
    }

    func rowLetsHelper(_ isOn: Bool) {
        followsNext = true
        letHelper(isOn)
    }

    private func letHelper(_ isOn: Bool) {
        MidgarHaptics.shared.play(.selection)
        model.setHelper(isOn, in: id)
    }

    func rowSettles(_ outcome: MidgarBoardOutcome) {
        let answers = views[.row(.verdict)]
        answers?.isUserInteractionEnabled = false
        followsNext = true
        MidgarHaptics.shared.play(outcome == .gone ? .success : .impact(.light))
        Task { [weak self, model, id] in
            let arrived = await model.settle(id, outcome)
            answers?.isUserInteractionEnabled = true
            if !arrived {
                self?.followsNext = false
                self?.say(BoardStrings.didNotGetThrough)
            }
        }
    }
}
#endif
