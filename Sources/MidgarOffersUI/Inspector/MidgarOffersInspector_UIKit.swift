#if canImport(UIKit) && (os(iOS) || os(visionOS))
import MidgarOffers
import UIKit

/// Every campaign that reached this install, whether it shows and if not why, by the names Lifestream counts. It opens with a long press on the Midgar card in Settings, on TestFlight and development builds only. Those builds count nothing, so without it a preview would look like silence.
///
/// It is a tool for Marcus and his testers and speaks English.
@MainActor
public final class MidgarOffersInspector: UITableViewController {
    private enum Section: Int, CaseIterable {
        case state, campaigns, actions
    }

    private let offers: MidgarOffers
    private var reports: [MidgarOfferReport] = []
    private var following: Task<Void, Never>?

    /// Opens the inspector from `card` after a long press, when this is a test install.
    public static func open(onLongPressOf card: UIView) {
        guard MidgarOffers.shared != nil, !(card.gestureRecognizers ?? []).contains(where: { $0 is InspectorPress }) else {
            return
        }
        card.addGestureRecognizer(InspectorPress())
    }

    init(offers: MidgarOffers) {
        self.offers = offers
        super.init(style: .insetGrouped)
        title = "Offers"
        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) })
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override public func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "line")
        reload()
        following = Task { [weak self, offers] in
            for await _ in offers.changes() {
                self?.reload()
            }
        }
    }

    override public func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || navigationController?.isBeingDismissed == true {
            following?.cancel()
        }
    }

    private func reload() {
        reports = offers.reports
        tableView.reloadData()
    }

    override public func numberOfSections(in tableView: UITableView) -> Int {
        Section.allCases.count
    }

    override public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch Section(rawValue: section) {
        case .state: 2
        case .campaigns: max(1, reports.count)
        case .actions: 2
        case nil: 0
        }
    }

    override public func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        Section(rawValue: section) == .campaigns ? "Campaigns" : nil
    }

    override public func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        Section(rawValue: section) == .state ? "Drafts are the campaigns that are not published. Nothing on this build is counted." : nil
    }

    override public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "line", for: indexPath)
        cell.accessoryView = nil
        cell.selectionStyle = .none
        var line = cell.defaultContentConfiguration()
        switch (Section(rawValue: indexPath.section), indexPath.row) {
        case (.state, 0):
            line.text = "Show drafts"
            let drafts = UISwitch(frame: .zero, primaryAction: UIAction { [weak self] action in
                guard let isOn = (action.sender as? UISwitch)?.isOn else { return }
                self?.showDrafts(isOn)
            })
            drafts.isOn = offers.isShowingDrafts
            cell.accessoryView = drafts
        case (.state, _):
            line.text = "Document"
            line.secondaryText = MidgarOffersInspectorText.document(offers.standing)
        case (.campaigns, let row):
            if reports.indices.contains(row) {
                line.text = MidgarOffersInspectorText.headline(reports[row])
                line.secondaryText = MidgarOffersInspectorText.lines(reports[row])
            } else {
                line.text = "None has reached this install"
            }
        case (.actions, 0):
            line.text = "Ask the service now"
            line.textProperties.color = view.tintColor
            cell.selectionStyle = .default
        case (.actions, _):
            line.text = "Forget what was shown here"
            line.textProperties.color = view.tintColor
            cell.selectionStyle = .default
        case (nil, _):
            break
        }
        line.secondaryTextProperties.numberOfLines = 0
        cell.contentConfiguration = line
        return cell
    }

    override public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard Section(rawValue: indexPath.section) == .actions else {
            return
        }
        Task { [offers] in
            indexPath.row == 0 ? await offers.refresh(force: true) : await offers.forgetWhatWasShown()
            reload()
        }
    }

    private func showDrafts(_ isOn: Bool) {
        Task { [offers] in
            await offers.showDrafts(isOn)
            reload()
        }
    }
}

/// The long press that opens the inspector. It asks at the moment of the press, since whether this is a test install is known only a little after launch.
private final class InspectorPress: UILongPressGestureRecognizer {
    init() {
        super.init(target: nil, action: nil)
        minimumPressDuration = 1.2
        addTarget(self, action: #selector(pressed))
    }

    @objc private func pressed() {
        guard state == .began, let offers = MidgarOffers.shared, offers.isInspectable, let host = nearestController else {
            return
        }
        host.present(UINavigationController(rootViewController: MidgarOffersInspector(offers: offers)), animated: true)
    }

    private var nearestController: UIViewController? {
        sequence(first: view as UIResponder?) { $0?.next }.lazy.compactMap { $0 as? UIViewController }.first
    }
}
#endif
