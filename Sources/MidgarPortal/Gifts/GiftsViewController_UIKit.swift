#if os(iOS)
import MidgarOffers
import MidgarUI
import UIKit

/// The giver's page: what a gift is and costs, and what came of the ones they gave.
@available(iOS 17.0, *)
@MainActor
final class GiftsViewController: PassPageController {
    private let gifts: MidgarGifts
    private let offer: MidgarOffer?
    private var page: GiftPage
    private lazy var source = Source(tableView: tableView) { [weak self] table, index, id in
        let cell = table.dequeueReusableCell(withIdentifier: "gift", for: index)
        self?.fill(cell, with: id)
        return cell
    }

    /// - Parameters:
    ///   - offer: The gift that is sold now, or nil to look after the ones that were given.
    init(_ gifts: MidgarGifts, offer: MidgarOffer?) {
        self.gifts = gifts
        self.offer = offer
        page = GiftPage(gifts.standing, offer: offer, own: PassHost.color)
        super.init(ring: page.ring, label: "Gifts ring")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = StoreStrings.gifts
        closes()
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "gift")
        source.defaultRowAnimation = .fade
        show(animated: false)
        NotificationCenter.default.addObserver(self, selector: #selector(changed), name: MidgarGifts.didChange, object: nil)
        Task { await gifts.refresh(force: true) }
    }

    @objc private func changed() {
        page = GiftPage(gifts.standing, offer: offer, own: PassHost.color)
        show(animated: true)
    }

    private func show(animated: Bool) {
        change {
            hero.ring.look = page.ring
            hero.say(page.headline, page.body, note: page.note)
            hero.secondary.isHidden = true
            hero.primary.isHidden = page.action == nil
            if let action = page.action { hero.primary.offer(action) { [weak self] in self?.give() } }
        }
        var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
        for (section, rows) in [page.given, page.received].enumerated() where !rows.isEmpty {
            snapshot.appendSections([section])
            snapshot.appendItems(rows.map(\.id))
        }
        source.givenTitle = page.givenTitle
        let known = Set(source.snapshot().itemIdentifiers)
        snapshot.reconfigureItems(snapshot.itemIdentifiers.filter(known.contains))
        source.apply(snapshot, animatingDifferences: animated && viewIfLoaded?.window != nil)
    }

    private func fill(_ cell: UITableViewCell, with id: String) {
        guard let row = (page.given + page.received).first(where: { $0.id == id }) else { return }
        cell.show(row.name, row.line, isLit: false)
        cell.accessoryView = row.link.map { sendAgain($0, to: row.name) }
    }

    private func sendAgain(_ link: URL, to name: String) -> UIView {
        let button = UIButton(configuration: .plain())
        button.configuration?.image = UIImage(systemName: "square.and.arrow.up")
        button.configuration?.baseForegroundColor = UIColor(white: 1, alpha: 0.7)
        button.accessibilityLabel = "\(PassStrings.sendAgain), \(name)"
        button.addAction(UIAction { [weak self, weak button] _ in self?.share(link, titled: GiftStrings.sent(PassHost.name), from: button) }, for: .primaryActionTriggered)
        button.sizeToFit()
        button.frame.size = CGSize(width: max(button.frame.width, 44), height: max(button.frame.height, 44))
        return button
    }

    /// Asks who the gift is for, takes the payment and shares the link. What is paid for already closes the form, so nobody pays twice.
    func give() {
        guard let product = offer?.deal.product, let pay = page.pay else { return }
        change { hero.complain(nil) }
        presentPassForm(PassForm(title: GiftStrings.whoFor, button: pay, theyRead: GiftStrings.theyRead, foot: GiftStrings.linkStays, signature: gifts.signature) { [gifts] friend, giver in
            do throws(MidgarGiftProblem) {
                let gift = try await gifts.give(product, for: friend, signedBy: giver)
                return gift.link.map(PassForm.Answer.link) ?? .paid(GiftStrings.problem(.isOnItsWay, app: PassHost.name))
            } catch {
                let words = GiftStrings.problem(error, app: PassHost.name)
                return switch error {
                case .cancelled: .nothing
                case .waitsForApproval, .isOnItsWay: .paid(words)
                default: .problem(words)
                }
            }
        }, titled: GiftStrings.sent(PassHost.name))
    }

    private final class Source: UITableViewDiffableDataSource<Int, String> {
        var givenTitle: String?

        override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
            sectionIdentifier(for: section) == 0 ? givenTitle : nil
        }
    }
}
#endif
