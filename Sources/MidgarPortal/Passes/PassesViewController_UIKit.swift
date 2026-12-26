#if os(iOS)
import LinkPresentation
import MidgarOffers
import MidgarStage
import MidgarUI
import UIKit

/// The owner's page: their ring, how many passes they have, what came of the ones they sent, and the app a friend earned them.
@available(iOS 17.0, *)
@MainActor
final class PassesViewController: PassPageController {
    private let passes: MidgarPasses
    private let isAfterPurchase: Bool
    private let facts = PassAppFacts.known
    private var page: PassPage
    private var sendsOnceShown = false
    private lazy var source = UITableViewDiffableDataSource<Int, String>(tableView: tableView) { [weak self] table, index, id in
        let cell = table.dequeueReusableCell(withIdentifier: "pass", for: index)
        self?.fill(cell, with: id)
        return cell
    }

    init(_ passes: MidgarPasses, isAfterPurchase: Bool = false) {
        self.passes = passes
        self.isAfterPurchase = isAfterPurchase
        page = PassPage(passes.standing, app: PassHost.name, own: PassHost.color, isAfterPurchase: isAfterPurchase, facts: facts)
        super.init(ring: page.ring, label: "Passes ring")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = isAfterPurchase ? nil : PassStrings.title
        closes()
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "pass")
        source.defaultRowAnimation = .fade
        show(animated: false)
        NotificationCenter.default.addObserver(self, selector: #selector(changed), name: MidgarPasses.didChange, object: nil)
        passes.didShow()
        Task { await passes.refresh(force: true) }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard sendsOnceShown else { return }
        sendsOnceShown = false
        send()
    }

    /// Goes straight on to what the page's own button does, for a button elsewhere that has said it already.
    func begin() {
        if let ready = page.ready {
            pick(for: ready, animated: false)
        } else {
            sendsOnceShown = page.canSend
        }
    }

    @objc private func changed() {
        page = PassPage(passes.standing, app: PassHost.name, own: PassHost.color, isAfterPurchase: isAfterPurchase, facts: facts)
        show(animated: true)
    }

    private func show(animated: Bool) {
        change {
            hero.ring.look = page.ring
            hero.say(page.headline, page.body, note: page.note)
            hero.primary.isHidden = page.ready == nil && !page.canSend
            hero.secondary.isHidden = true
            switch (page.ready, page.canSend) {
            case (let ready?, let canSend):
                hero.primary.offer(PassStrings.pick) { [weak self] in self?.pick(for: ready) }
                if canSend { hero.secondary.offer(PassStrings.send) { [weak self] in self?.send() } }
            case (nil, true):
                hero.primary.offer(PassStrings.send) { [weak self] in self?.send() }
            case (nil, false):
                break
            }
        }
        var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
        if !page.rows.isEmpty {
            snapshot.appendSections([0])
            snapshot.appendItems(page.rows.map(\.id))
            let known = Set(source.snapshot().itemIdentifiers)
            snapshot.reconfigureItems(page.rows.map(\.id).filter(known.contains))
        }
        source.apply(snapshot, animatingDifferences: animated && viewIfLoaded?.window != nil)
    }

    private func row(_ id: String) -> PassPage.Row? {
        page.rows.first { $0.id == id }
    }

    private func fill(_ cell: UITableViewCell, with id: String) {
        guard let row = row(id) else { return }
        var content = UIListContentConfiguration.subtitleCell()
        content.text = row.name
        content.secondaryText = row.line
        content.textProperties.color = .white
        content.secondaryTextProperties.color = row.isReady ? MidgarTheme.current.uiAccent : UIColor(white: 1, alpha: 0.62)
        content.textToSecondaryTextVerticalPadding = 3
        cell.contentConfiguration = content
        var ground = UIBackgroundConfiguration.listGroupedCell()
        ground.backgroundColor = UIColor(white: 1, alpha: 0.07)
        cell.backgroundConfiguration = ground
        cell.accessoryType = row.isReady ? .disclosureIndicator : .none
        cell.accessoryView = row.link == nil && !row.isWaiting ? nil : menu(for: row)
        cell.selectionStyle = row.isReady ? .default : .none
    }

    /// What can still be done about a pass nobody has opened, in reach of a thumb and of VoiceOver.
    private func menu(for row: PassPage.Row) -> UIView {
        let button = UIButton(configuration: .plain())
        button.configuration?.image = UIImage(systemName: "ellipsis.circle")
        button.configuration?.baseForegroundColor = UIColor(white: 1, alpha: 0.7)
        button.showsMenuAsPrimaryAction = true
        button.accessibilityLabel = row.name
        var actions: [UIAction] = []
        if let link = row.link {
            actions.append(UIAction(title: PassStrings.sendAgain, image: UIImage(systemName: "square.and.arrow.up")) { [weak self, weak button] _ in
                self?.share(link, from: button)
            })
        }
        actions.append(UIAction(title: PassStrings.takeBack, image: UIImage(systemName: "arrow.uturn.backward")) { [weak self] _ in
            self?.takeBack(row.id)
        })
        button.menu = UIMenu(children: actions)
        button.sizeToFit()
        button.frame.size.width = max(button.frame.width, 44)
        button.frame.size.height = max(button.frame.height, 44)
        return button
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard let id = source.itemIdentifier(for: indexPath), row(id)?.isReady == true else { return }
        pick(for: id)
    }

    private func pick(for id: String, animated: Bool = true) {
        guard let pass = passes.standing.passes.first(where: { $0.id == id }) else { return }
        navigationController?.pushViewController(PassPickerViewController(passes, pass: pass, facts: facts), animated: animated)
    }

    private func takeBack(_ id: String) {
        Task {
            do throws(MidgarPassProblem) {
                try await passes.takeBack(id)
                MidgarHaptics.shared.play(.success)
            } catch {
                change { hero.complain(PassStrings.problem(error, app: PassHost.name)) }
            }
        }
    }

    #if DEBUG
    /// Goes on to `page` as a tap on its button does.
    func rehearse(_ page: String) {
        switch (page, self.page.ready) {
        case ("send", _): send()
        case ("pick", let ready?): pick(for: ready)
        default: break
        }
    }
    #endif

    private func send() {
        change { hero.complain(nil) }
        let page = PassSendViewController(signature: passes.signature) { [passes] (friend, giver) async throws(MidgarPassProblem) -> URL? in
            try await passes.lend(for: friend, signedBy: giver).link
        } onLink: { [weak self] link in
            self?.dismiss(animated: true) { self?.share(link, from: self?.hero.primary) }
        }
        let navigation = UINavigationController(rootViewController: page)
        navigation.overrideUserInterfaceStyle = .dark
        navigation.sheetPresentationController?.detents = [.medium(), .large()]
        navigation.sheetPresentationController?.prefersGrabberVisible = true
        present(navigation, animated: true)
    }

    private func share(_ link: URL, from anchor: UIView?) {
        let days = PassPage.days(passes.standing.days)
        let sheet = UIActivityViewController(activityItems: [PassShareItem(link, title: PassStrings.lent(PassHost.name, for: days))], applicationActivities: nil)
        sheet.completionWithItemsHandler = { [weak self] _, isDone, _, _ in
            guard isDone else { return }
            self?.hero.ring.pulse()
            MidgarHaptics.shared.play(.success)
        }
        let from = anchor ?? view
        sheet.popoverPresentationController?.sourceView = from
        sheet.popoverPresentationController?.sourceRect = from?.bounds ?? .zero
        present(sheet, animated: true)
    }
}

/// A pass in the share sheet: the link, with the app's icon and what it is beside it.
private final class PassShareItem: NSObject, UIActivityItemSource {
    private let link: URL
    private let title: String

    init(_ link: URL, title: String) {
        self.link = link
        self.title = title
    }

    func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any { link }
    func activityViewController(_ controller: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?) -> Any? { link }
    func activityViewController(_ controller: UIActivityViewController, subjectForActivityType type: UIActivity.ActivityType?) -> String { title }

    func activityViewControllerLinkMetadata(_ controller: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = title
        metadata.originalURL = link
        metadata.url = link
        metadata.iconProvider = Self.icon.map(NSItemProvider.init(object:))
        return metadata
    }

    /// The app's own icon, as the system built it into the app.
    private static var icon: UIImage? {
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
        return ((primary?["CFBundleIconFiles"] as? [String])?.last ?? primary?["CFBundleIconName"] as? String).flatMap(UIImage.init(named:))
    }
}
#endif
