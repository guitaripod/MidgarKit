#if os(iOS) || os(visionOS)
import MidgarBoard
import MidgarUI
import UIKit

/// The bug board on iPhone, iPad and Apple Vision: a sheet over whatever the person was doing, which is still there when they are done. It opens on the first screen or on one conversation.
final class BoardSheet: UINavigationController, BoardScreen {
    private let model: MidgarBoardModel
    private let theme: MidgarTheme
    private let privacyPolicy: URL?
    private var fades = false
    private lazy var tapAround = UITapGestureRecognizer(target: self, action: #selector(tappedAround))

    init(model: MidgarBoardModel, theme: MidgarTheme, privacyPolicy: URL?, entrance: BoardEntrance, conversation: UUID?) {
        self.model = model
        self.theme = theme
        self.privacyPolicy = privacyPolicy
        super.init(nibName: nil, bundle: nil)
        delegate = self
        let home = homePage(entrance)
        setViewControllers([home] + (conversation.map { [conversationPage($0, isFresh: false)] } ?? []), animated: false)
        configureSheet()
        configureBar()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard tapAround.view == nil, let ground = presentationController?.containerView else {
            return
        }
        tapAround.cancelsTouchesInView = false
        tapAround.delegate = self
        ground.addGestureRecognizer(tapAround)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        BoardStage.left(self)
    }

    func show(_ conversation: UUID) {
        guard (topViewController as? BoardConversationPage)?.id != conversation else {
            return
        }
        popToRootViewController(animated: false)
        pushViewController(conversationPage(conversation, isFresh: false), animated: true)
    }

    private func configureSheet() {
        modalPresentationStyle = UIDevice.current.userInterfaceIdiom == .phone ? .pageSheet : .formSheet
        preferredContentSize = CGSize(width: 580, height: 760)
        presentationController?.delegate = self
    }

    private func configureBar() {
        navigationBar.tintColor = theme.accentWords.uiColor
        #if os(iOS)
        let look = UINavigationBarAppearance()
        look.configureWithTransparentBackground()
        look.titleTextAttributes = [.font: theme.uiFont(.headline), .foregroundColor: theme.uiLabel]
        let raised = UINavigationBarAppearance()
        if #available(iOS 26.0, *) {
            raised.configureWithTransparentBackground()
        } else {
            raised.configureWithDefaultBackground()
        }
        raised.titleTextAttributes = look.titleTextAttributes
        navigationBar.scrollEdgeAppearance = look
        navigationBar.compactScrollEdgeAppearance = look
        navigationBar.standardAppearance = raised
        navigationBar.compactAppearance = raised
        #endif
    }
}

// MARK: - The pages

private extension BoardSheet {
    func homePage(_ entrance: BoardEntrance) -> BoardHomePage {
        let page = BoardHomePage(model: model, theme: theme, entrance: entrance)
        page.navigationItem.backButtonTitle = BoardStrings.back
        page.navigationItem.backButtonDisplayMode = .minimal
        page.navigationItem.rightBarButtonItems = [closeItem()]
        page.onBegan = { [weak self] id in self?.begin(id) }
        page.onOpen = { [weak self] id in
            guard let self else { return }
            pushViewController(conversationPage(id, isFresh: false), animated: true)
        }
        page.onFacts = { [weak self] report in self?.showFacts(of: report) }
        return page
    }

    func conversationPage(_ id: UUID, isFresh: Bool) -> BoardConversationPage {
        let page = BoardConversationPage(model: model, theme: theme, id: id, isFresh: isFresh)
        page.navigationItem.backButtonDisplayMode = .minimal
        page.navigationItem.rightBarButtonItems = [closeItem()]
        page.onFacts = { [weak self] report in self?.showFacts(of: report) }
        page.onStartedOver = { [weak self] new in self?.begin(new) }
        page.onGone = { [weak self, weak page] in self?.leave(page) }
        return page
    }

    func closeItem() -> UIBarButtonItem {
        let item = UIBarButtonItem(systemItem: .close, primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) })
        item.accessibilityIdentifier = "board.close"
        return item
    }

    /// Goes to the conversation just begun. It lies on the first screen, whatever was open before.
    func begin(_ id: UUID) {
        guard let home = viewControllers.first else {
            return
        }
        fades = true
        setViewControllers([home, conversationPage(id, isFresh: true)], animated: true)
    }

    func showFacts(of report: BoardFactsSubject) {
        let isForKids = model.configuration.audience == .grownUps
        let page = BoardFactsPage(model: model, theme: theme, subject: report, privacyPolicy: isForKids ? nil : privacyPolicy)
        page.navigationItem.rightBarButtonItems = [closeItem()]
        pushViewController(page, animated: true)
    }

    /// Goes back to the first screen from a conversation that no longer exists.
    func leave(_ page: UIViewController?) {
        guard let page, viewControllers.contains(page) else {
            return
        }
        popToRootViewController(animated: viewIfLoaded?.window != nil)
    }
}

extension BoardSheet: UIGestureRecognizerDelegate {
    var isWriting: Bool {
        (topViewController as? BoardPage)?.composer.isWriting == true
    }

    /// On an iPad the app can be seen around the board, and a tap there puts the keyboard away as one on the board does.
    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        recognizer !== tapAround || (isWriting && touch.view?.isDescendant(of: view) != true)
    }

    /// The dimmed ground has a tap of its own, which would keep this one from being heard.
    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        recognizer === tapAround
    }

    /// The same tap also asks the system to close the board, and the answer is no only while somebody writes. So the
    /// writing ends a turn later, once that has been answered.
    @objc private func tappedAround() {
        DispatchQueue.main.async { [weak self] in
            self?.view.endEditing(true)
        }
    }
}

extension BoardSheet: UIAdaptivePresentationControllerDelegate {
    /// While somebody writes, pulling the board down puts the keyboard away first. Only the next pull closes it.
    func presentationControllerShouldDismiss(_ presentationController: UIPresentationController) -> Bool {
        !isWriting
    }

    func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
        view.endEditing(true)
    }
}

extension BoardSheet: UINavigationControllerDelegate {
    func navigationController(_ navigationController: UINavigationController, animationControllerFor operation: UINavigationController.Operation, from fromVC: UIViewController, to toVC: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? {
        guard fades, operation == .push else {
            return nil
        }
        fades = false
        return BoardFade()
    }
}
#endif
