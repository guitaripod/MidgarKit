#if os(iOS) || os(visionOS)
import MidgarBoard
import MidgarCore
import MidgarUI
import UIKit
import UniformTypeIdentifiers

/// A page of the board: what there is to read scrolls, and the place to write stays under it, above the keyboard. Both pages write the same way, so everything about words and pictures is here.
class BoardPage: UIViewController {
    static let widest: CGFloat = 620

    let model: MidgarBoardModel
    let theme: MidgarTheme
    let scroll = BoardScroll()
    let content = UIStackView.board(.vertical, spacing: 0)
    let composer: BoardComposer
    private let picker = BoardPicturePicker()
    private let show = BoardPictureShow()
    /// Everything above the composer, where a short message can be seen whatever the keyboard covers.
    private let clearing = UIView()
    private let shore = BoardShoreView()
    #if os(visionOS)
    private let pane = BoardPaneView()
    #endif

    /// The conversation the words belong to; nil begins a new one.
    var conversation: UUID? {
        nil
    }

    /// Whether the page stays at its end while it grows, as a conversation does.
    var keepsEnd: Bool {
        false
    }

    /// Whether the person can write here right now.
    var takesWords: Bool {
        get { !composer.isHidden }
        set {
            guard newValue == composer.isHidden else {
                return
            }
            composer.isHidden = !newValue
            shore.isHidden = !newValue
            view.endEditing(!newValue)
            view.setNeedsLayout()
        }
    }

    init(model: MidgarBoardModel, theme: MidgarTheme) {
        self.model = model
        self.theme = theme
        composer = BoardComposer(theme: theme, takesPictures: model.configuration.audience == .everyone)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        #if os(visionOS)
        view.backgroundColor = .clear
        #else
        view.backgroundColor = theme.uiBackground
        #endif
        view.tintColor = theme.uiAccent
        buildScroll()
        buildComposer()
        view.addInteraction(UIDropInteraction(delegate: self))
        Task { [weak self] in
            await self?.model.ready()
            self?.takeUpDraft()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        makeRoomForComposer()
        #if os(visionOS)
        pane.floor = composer.isHidden ? nil : composer.frame.minY
        #endif
        composer.room = view.keyboardLayoutGuide.layoutFrame.minY - view.safeAreaInsets.top - 12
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
        let alert = UIAlertController(title: BoardStrings.deleteQuestion, message: BoardStrings.deleteConsequence, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: BoardStrings.cancel, style: .cancel))
        alert.addAction(UIAlertAction(title: BoardStrings.delete, style: .destructive) { _ in delete() })
        present(alert, animated: true)
    }

    /// Says something short that needs no answer.
    func say(_ message: String) {
        MidgarToastPresenter.show(MidgarToast(message), in: clearing, theme: theme)
    }
}

// MARK: - Layout

private extension BoardPage {
    func buildScroll() {
        scroll.alwaysBounceVertical = true
        #if os(iOS)
        scroll.keyboardDismissMode = .interactive
        if #available(iOS 26, *) {
            scroll.topEdgeEffect.style = .soft
        }
        #endif
        scroll.contentInsetAdjustmentBehavior = .always
        scroll.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        #if os(visionOS)
        view.fill(with: pane)
        pane.addSubview(scroll)
        #else
        view.addSubview(scroll)
        #endif
        scroll.addSubview(content)
        let full = content.widthAnchor.constraint(equalTo: scroll.safeAreaLayoutGuide.widthAnchor, constant: -40)
        full.priority = .almostRequired
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 8),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            content.centerXAnchor.constraint(equalTo: scroll.safeAreaLayoutGuide.centerXAnchor),
            content.widthAnchor.constraint(lessThanOrEqualToConstant: Self.widest),
            scroll.contentLayoutGuide.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            full
        ])
    }

    func buildComposer() {
        composer.delegate = self
        composer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(composer)
        clearing.isUserInteractionEnabled = false
        clearing.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(clearing)
        let full = composer.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor, constant: -24)
        full.priority = .almostRequired
        let top = clearing.topAnchor.constraint(equalTo: view.topAnchor)
        top.priority = .almostRequired
        NSLayoutConstraint.activate([
            composer.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            composer.widthAnchor.constraint(lessThanOrEqualToConstant: Self.widest + 16),
            composer.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -8),
            top,
            clearing.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            clearing.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            clearing.bottomAnchor.constraint(equalTo: composer.topAnchor),
            full
        ])
        #if os(iOS)
        shore.color = theme.uiBackground
        shore.translatesAutoresizingMaskIntoConstraints = false
        view.insertSubview(shore, belowSubview: composer)
        NSLayoutConstraint.activate([
            shore.topAnchor.constraint(equalTo: composer.topAnchor, constant: -22),
            shore.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            shore.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            shore.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        #endif
    }

    /// Lets the last line be scrolled above the composer, wherever the keyboard put it.
    func makeRoomForComposer() {
        let covered = composer.isHidden ? 16 : max(0, view.bounds.maxY - composer.frame.minY - view.safeAreaInsets.bottom) + 16
        guard abs(scroll.contentInset.bottom - covered) > 0.5 else {
            return
        }
        let stays = keepsEnd && isAtEnd
        scroll.contentInset.bottom = covered
        scroll.verticalScrollIndicatorInsets.bottom = covered - 12
        if stays {
            scrollToEnd(animated: false)
        }
    }
}

extension BoardPage {
    /// Where the page is scrolled to when its last line is on screen.
    var end: CGFloat {
        max(-scroll.adjustedContentInset.top, scroll.contentSize.height + scroll.adjustedContentInset.bottom - scroll.bounds.height)
    }

    var isAtEnd: Bool {
        scroll.contentOffset.y >= end - 40
    }

    func scrollToEnd(animated: Bool) {
        scroll.setContentOffset(CGPoint(x: 0, y: end), animated: animated && !UIAccessibility.isReduceMotionEnabled)
    }
}

// MARK: - Writing

extension BoardPage: BoardComposerDelegate {
    func composer(_ composer: BoardComposer, changed draft: MidgarBoardDraft) {
        draftChanged(draft)
        model.keep(draft, in: conversation)
    }

    func composerSends(_ composer: BoardComposer) {
        send(composer.draft)
    }

    func composerWantsPictures(_ composer: BoardComposer) {
        guard let room = room() else {
            return
        }
        Task {
            let providers = await picker.pick(from: self, limit: room)
            await take(providers.map(Self.reading))
        }
    }

    func composer(_ composer: BoardComposer, received pictures: [UIImage]) {
        guard let room = room() else {
            return
        }
        Task {
            await take(pictures.prefix(room).map(Self.reading))
        }
    }

    func composer(_ composer: BoardComposer, removes picture: MidgarBoardPicture) {
        model.drop(picture)
        draftChanged(composer.draft)
        model.keep(composer.draft, in: conversation)
    }

    func composer(_ composer: BoardComposer, thumbnailOf picture: MidgarBoardPicture) async -> UIImage? {
        guard let data = await model.picture(picture.id, in: conversation ?? picture.id) else {
            return nil
        }
        return await BoardThumbnail.make(data, points: 180, scale: traitCollection.displayScale)
    }

    /// Opens a picture so the person can circle what is wrong. The changed picture takes the place of the old one.
    func composer(_ composer: BoardComposer, opens picture: MidgarBoardPicture) {
        Task {
            guard let data = await model.picture(picture.id, in: conversation ?? picture.id) else {
                return
            }
            show.draw(on: data, title: BoardStrings.markUpPicture, from: self) { [weak self] drawn in
                Task { await self?.exchange(picture, for: drawn) }
            }
        }
    }

    /// Shows the pictures of a message large.
    func open(_ picture: MidgarBoardPicture, among pictures: [MidgarBoardPicture], in conversation: UUID) {
        Task {
            var found: [Data] = []
            var first = 0
            for other in pictures {
                guard let data = await model.picture(other.id, in: conversation) else {
                    continue
                }
                if other == picture {
                    first = found.count
                }
                found.append(data)
            }
            guard !found.isEmpty else {
                return
            }
            let titles = found.indices.map { BoardStrings.picture($0 + 1, of: found.count) }
            show.show(found, first: first, titles: titles, from: self)
        }
    }

    private func exchange(_ old: MidgarBoardPicture, for data: Data) async {
        guard let index = composer.draft.pictures.firstIndex(of: old), let new = await model.add(data) else {
            return
        }
        var draft = composer.draft
        draft.pictures[index] = new
        set(draft)
        model.drop(old)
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

    private static func reading(_ provider: NSItemProvider) -> () async -> Data? {
        { await BoardPicturePicker.data(from: provider) }
    }

    private static func reading(_ picture: UIImage) -> () async -> Data? {
        { await Task.detached { picture.jpegData(compressionQuality: 0.95) ?? picture.pngData() }.value }
    }

    /// Takes in pictures that still have to be read, one after another.
    private func take(_ readings: [() async -> Data?]) async {
        composer.arriving += readings.count
        for read in readings {
            let data = await read()
            composer.arriving -= 1
            guard let data else {
                say(BoardStrings.unreadablePicture)
                continue
            }
            await take(data)
        }
    }

    /// Takes one picture into the message being written.
    func take(_ data: Data) async {
        composer.arriving += 1
        let picture = await model.add(data)
        composer.arriving -= 1
        guard let picture else {
            say(BoardStrings.unreadablePicture)
            return
        }
        var draft = composer.draft
        draft.pictures.append(picture)
        set(draft)
        BoardFocus.say(BoardStrings.picture(draft.pictures.count, of: draft.pictures.count))
    }
}

// MARK: - Pictures dropped onto the page

extension BoardPage: UIDropInteractionDelegate {
    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: any UIDropSession) -> Bool {
        composer.takesPictures && !composer.isHidden && session.hasItemsConforming(toTypeIdentifiers: [UTType.image.identifier])
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: any UIDropSession) -> UIDropProposal {
        UIDropProposal(operation: .copy)
    }

    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: any UIDropSession) {
        guard let room = room() else {
            return
        }
        let readings = session.items.prefix(room).map { Self.reading($0.itemProvider) }
        Task {
            await take(readings)
        }
    }
}
#endif
