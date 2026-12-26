#if os(iOS)
import MidgarOffers
import MidgarStage
import MidgarUI
import UIKit

/// Where an owner picks the app a friend earned them. The ring takes the colour of the app that is chosen.
@available(iOS 17.0, *)
@MainActor
final class PassPickerViewController: PassPageController {
    private let passes: MidgarPasses
    private let pass: MidgarPass
    private let facts: PassAppFacts
    private var apps: [MidgarApp] = []
    private var chosen: MidgarApp?
    private var isDone = false

    init(_ passes: MidgarPasses, pass: MidgarPass, facts: PassAppFacts) {
        self.passes = passes
        self.pass = pass
        self.facts = facts
        super.init(ring: PassPage.ring(passes.standing, own: PassHost.color, facts), label: "Picker ring")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = PassStrings.pick
        tableView.register(PassAppCell.self, forCellReuseIdentifier: "app")
        let app = PassHost.name
        hero.say(PassStrings.pick, pass.label.map { PassStrings.hasKept($0, app) } ?? PassStrings.friendHasKept(app))
        hero.primary.isHidden = true
        Task {
            let choice = await passes.choice(for: pass)
            apps = choice.compactMap { facts.apps[$0] }.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
            tableView.reloadData()
        }
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 1 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { isDone ? 0 : apps.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "app", for: indexPath)
        (cell as? PassAppCell)?.show(apps[indexPath.row], isChosen: apps[indexPath.row].id == chosen?.id)
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard !hero.primary.isWorking else { return }
        let app = apps[indexPath.row]
        chosen = app
        MidgarHaptics.shared.play(.selection)
        for case let cell as PassAppCell in tableView.visibleCells { cell.isChosen = cell.app?.id == app.id }
        var look = PassPage.ring(passes.standing, own: PassHost.color, facts)
        if let color = app.slug.flatMap(facts.color), !look.friends.isEmpty { look.friends[look.friends.count - 1] = color }
        hero.ring.look = look
        change {
            hero.complain(nil)
            hero.primary.offer(PassStrings.take(app.shortName)) { [weak self] in self?.take(app) }
        }
        tableView.scrollRectToVisible(tableView.convert(hero.primary.bounds, from: hero.primary).insetBy(dx: 0, dy: -20), animated: true)
    }

    private func take(_ app: MidgarApp) {
        guard let slug = app.slug, !hero.primary.isWorking else { return }
        hero.primary.isWorking = true
        Task {
            do throws(MidgarPassProblem) {
                try await passes.pick(slug, for: pass.id)
                celebrate(app)
            } catch {
                change { hero.complain(PassStrings.problem(error, app: PassHost.name)) }
            }
            hero.primary.isWorking = false
        }
    }

    private func celebrate(_ app: MidgarApp) {
        MidgarHaptics.shared.play(.success)
        hero.ring.pulse()
        isDone = true
        tableView.reloadData()
        navigationItem.hidesBackButton = true
        closes()
        change {
            hero.say(PassStrings.nowYours(app.shortName), PassStrings.yoursEverywhere)
            hero.primary.offer(PassStrings.appStore) { UIApplication.shared.open(InstalledApps.installedURL(for: app) ?? app.storeURL) }
        }
        UIAccessibility.post(notification: .screenChanged, argument: hero)
    }
}

/// One app that may be picked.
@available(iOS 17.0, *)
@MainActor
private final class PassAppCell: UITableViewCell {
    private(set) var app: MidgarApp?
    private var icon: UIView?
    private let words = UIStackView()
    private let name = UILabel()
    private let line = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        for (label, style, color) in [(name, MidgarTextStyle.headline, UIColor.white), (line, .subheadline, UIColor(white: 1, alpha: 0.62))] {
            label.font = MidgarTheme.current.uiFont(style)
            label.adjustsFontForContentSizeCategory = true
            label.textColor = color
            label.numberOfLines = 0
            words.addArrangedSubview(label)
        }
        words.axis = .vertical
        words.spacing = 2
        words.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(words)
        let margins = contentView.layoutMarginsGuide
        NSLayoutConstraint.activate([
            words.leadingAnchor.constraint(equalTo: margins.leadingAnchor, constant: Self.side + 14),
            words.trailingAnchor.constraint(equalTo: margins.trailingAnchor),
            words.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            words.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: 12),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.side + 20)
        ])
        var ground = UIBackgroundConfiguration.listGroupedCell()
        ground.backgroundColor = UIColor(white: 1, alpha: 0.07)
        backgroundConfiguration = ground
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static let side: CGFloat = 48

    /// Every row keeps the mark's room, so choosing one never wraps its words anew.
    var isChosen = false {
        didSet {
            tintColor = isChosen ? MidgarTheme.current.uiAccent : .clear
            accessibilityTraits = isChosen ? [.button, .selected] : .button
        }
    }

    func show(_ app: MidgarApp, isChosen: Bool) {
        accessoryType = .checkmark
        name.text = app.shortName
        line.text = app.tagline ?? app.genre
        line.isHidden = line.text == nil
        self.isChosen = isChosen
        guard self.app != app else { return }
        self.app = app
        icon?.removeFromSuperview()
        let icon = YourMidgarIconView(app: app, side: Self.side)
        contentView.addSubview(icon)
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            icon.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
        self.icon = icon
    }
}
#endif
