#if os(tvOS)
import MidgarBoard
import MidgarUI
import SwiftUI

/// The board on Apple TV: over the whole screen, with a picture and a few words on one side and what to choose on the other. The remote's back button goes back a page and then leaves.
final class BoardTVScreen: UIHostingController<BoardTVRoot>, BoardScreen {
    private let route: BoardTVRoute

    init(model: MidgarBoardModel, theme: MidgarTheme, privacyPolicy: URL?, entrance: BoardEntrance, conversation: UUID?) {
        route = BoardTVRoute(model: model, entrance: entrance, conversation: conversation)
        super.init(rootView: BoardTVRoot(route: route, theme: theme, privacyPolicy: privacyPolicy))
        modalPresentationStyle = .fullScreen
        route.onClose = { [weak self] in self?.dismiss(animated: true) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        BoardStage.left(self)
    }

    func show(_ conversation: UUID) {
        route.show(conversation)
    }
}

/// Where on the board the person is. It also tells SwiftUI whenever the model has something new.
@MainActor
final class BoardTVRoute: ObservableObject {
    enum Place: Hashable {
        case writing(MidgarBoardStarter)
        case conversation(UUID)
        case facts(BoardFactsSubject)
    }

    let model: MidgarBoardModel
    @Published var places: [Place]
    /// Leaves the board.
    var onClose: () -> Void = {}
    private let entrance: BoardEntrance

    init(model: MidgarBoardModel, entrance: BoardEntrance, conversation: UUID?) {
        self.model = model
        self.entrance = entrance
        places = conversation.map { [.conversation($0)] } ?? []
        model.observe(self) { [weak self] in self?.objectWillChange.send() }
    }

    func show(_ conversation: UUID) {
        places = [.conversation(conversation)]
    }

    /// Keeps what the person is writing for a new report, with the crash they came from.
    func keep(_ text: String, _ starter: MidgarBoardStarter) {
        model.keep(draft(text, starter), in: nil)
    }

    /// Sends a report and goes to the conversation it begins.
    func send(_ text: String, _ starter: MidgarBoardStarter) {
        model.send(draft(text, starter).worded, through: entrance.door).map(show)
    }

    /// Shows what goes along with a new report, before the person chose how to begin.
    func showFacts() {
        places.append(.facts(.draft(draft("", nil), through: entrance.door)))
    }

    private func draft(_ text: String, _ starter: MidgarBoardStarter?) -> MidgarBoardDraft {
        MidgarBoardDraft(text: text, starter: starter, crash: entrance.crash ?? model.draft(in: nil).crash)
    }

    /// Goes back to the first screen when the conversation on screen is gone.
    func leave(_ conversation: UUID) {
        if places.contains(.conversation(conversation)) {
            places = []
        }
    }
}

/// The pages of the board, one behind the other.
struct BoardTVRoot: View {
    @ObservedObject var route: BoardTVRoute
    let theme: MidgarTheme
    let privacyPolicy: URL?

    var body: some View {
        NavigationStack(path: $route.places) {
            BoardTVHome(route: route, theme: theme)
                .navigationDestination(for: BoardTVRoute.Place.self) { place in
                    switch place {
                    case .writing(let starter): BoardTVWriting(route: route, theme: theme, starter: starter)
                    case .conversation(let id): BoardTVConversation(route: route, theme: theme, id: id).id(id)
                    case .facts(let report): BoardTVFacts(route: route, theme: theme, subject: report, privacyPolicy: privacyPolicy)
                    }
                }
        }
        .background(theme.background.color.ignoresSafeArea())
        .tint(theme.accent.color)
    }
}
#endif
