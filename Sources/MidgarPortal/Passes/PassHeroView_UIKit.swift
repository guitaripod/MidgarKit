#if os(iOS)
import MidgarOffers
import MidgarStage
import MidgarUI
import UIKit

/// The top of every page about passes: the ring, a headline, what it means, and what to do about it. The rest of the page scrolls under it.
@available(iOS 17.0, *)
@MainActor
final class PassHeroView: UIView {
    let ring: MidgarRingView
    let primary = PassHeroView.button(isProminent: true)
    let secondary = PassHeroView.button(isProminent: false)
    private let headline = PassHeroView.label(.title, color: .white)
    private let note = PassHeroView.label(.subheadline, color: UIColor(white: 1, alpha: 0.62))
    private let body = PassHeroView.label(.callout, color: UIColor(white: 1, alpha: 0.74))
    private let problem = PassHeroView.label(.subheadline, color: UIColor(red: 1, green: 0.72, blue: 0.42, alpha: 1))
    private let words: UIStackView
    private lazy var ringHeight = ring.heightAnchor.constraint(equalToConstant: Self.tallestRing)

    private static let tallestRing: CGFloat = 300
    private static let widest: CGFloat = 460

    init(ring look: MidgarRingLook, label: String) {
        ring = MidgarRingView(label: label, look: look)
        words = UIStackView(arrangedSubviews: [headline, note, body, problem, primary, secondary])
        super.init(frame: .zero)
        preservesSuperviewLayoutMargins = true
        words.axis = .vertical
        words.spacing = 10
        words.setCustomSpacing(22, after: body)
        words.setCustomSpacing(16, after: problem)
        for view in [ring, words] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        let width = words.widthAnchor.constraint(equalTo: layoutMarginsGuide.widthAnchor)
        width.priority = .defaultHigh
        NSLayoutConstraint.activate([
            ring.topAnchor.constraint(equalTo: topAnchor),
            ring.leadingAnchor.constraint(equalTo: leadingAnchor),
            ring.trailingAnchor.constraint(equalTo: trailingAnchor),
            ringHeight,
            words.topAnchor.constraint(equalTo: ring.bottomAnchor, constant: -8),
            words.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -20),
            words.centerXAnchor.constraint(equalTo: centerXAnchor),
            words.widthAnchor.constraint(lessThanOrEqualToConstant: Self.widest),
            words.leadingAnchor.constraint(greaterThanOrEqualTo: layoutMarginsGuide.leadingAnchor),
            width
        ])
        headline.accessibilityTraits = .header
        ring.turns(under: self)
        [note, problem, secondary].forEach { $0.isHidden = true }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func say(_ headline: String, _ body: String, note: String? = nil) {
        self.headline.text = headline
        self.body.text = body
        self.body.isHidden = body.isEmpty
        words.setCustomSpacing(body.isEmpty && note == nil ? 22 : 6, after: self.headline)
        self.note.text = note
        self.note.isHidden = note == nil
        complain(nil)
    }

    /// Says what went wrong, in place, so nothing has to be closed before trying again.
    func complain(_ text: String?) {
        problem.text = text
        problem.isHidden = text == nil
        if let text { UIAccessibility.post(notification: .announcement, argument: text) }
    }

    /// The height the page has room for, which a phone on its side has little of.
    func fit(in page: CGSize) {
        let isLarge = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        let share = isLarge ? 0.26 : 0.42
        let height = min(Self.tallestRing, max(130, page.height * share), page.width * 0.86).rounded()
        if ringHeight.constant != height { ringHeight.constant = height }
    }

    private static func label(_ style: MidgarTextStyle, color: UIColor) -> UILabel {
        let label = PassBalancedLabel()
        label.font = MidgarTheme.current.uiFont(style)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color
        label.textAlignment = .center
        label.numberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        return label
    }

    private static func button(isProminent: Bool) -> UIButton {
        var configuration = isProminent ? UIButton.Configuration.filled() : .plain()
        configuration.cornerStyle = .capsule
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 15, leading: 22, bottom: 15, trailing: 22)
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { old in
            var new = old
            new.font = MidgarTheme.current.uiFont(isProminent ? .headline : .callout)
            return new
        }
        if isProminent {
            let accent = MidgarTheme.current.accent
            configuration.baseBackgroundColor = accent.uiColor
            configuration.baseForegroundColor = accent.ink.uiColor
        } else {
            configuration.baseForegroundColor = UIColor(white: 1, alpha: 0.8)
        }
        let button = UIButton(configuration: configuration)
        button.titleLabel?.textAlignment = .center
        button.configurationUpdateHandler = { $0.alpha = $0.isHighlighted ? 0.7 : 1 }
        return button
    }
}

/// Centred words on lines of about the same length, so no language leaves its last word alone on a line.
@available(iOS 17.0, *)
final class PassBalancedLabel: UILabel {
    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.insetBy(dx: (rect.width - Self.width(of: attributedText, within: rect.width)) / 2, dy: 0))
    }

    /// The narrowest width that takes no more lines than `most` does.
    static func width(of text: NSAttributedString?, within most: CGFloat) -> CGFloat {
        guard let text, text.length > 0, most > 1 else { return most }
        let words = wrapping(text)
        let height = { (width: CGFloat) in words.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin, context: nil).height }
        let tallest = height(most) + 0.5
        var narrow = most / 2, wide = most
        while wide - narrow > 2 {
            let middle = (narrow + wide) / 2
            if height(middle) <= tallest { wide = middle } else { narrow = middle }
        }
        return min(most, wide.rounded(.up) + 1)
    }

    /// `text` set to wrap by words, since a label's own text says to cut the line off, and is then measured as one line however narrow it gets.
    private static func wrapping(_ text: NSAttributedString) -> NSAttributedString {
        let words = NSMutableAttributedString(attributedString: text)
        let style = (text.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle ?? NSMutableParagraphStyle()
        style.lineBreakMode = .byWordWrapping
        words.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: words.length))
        return words
    }
}

extension UIButton {
    /// Shows `title` and does `action`, in place of whatever it did before.
    @MainActor
    func offer(_ title: String, _ action: @escaping () -> Void) {
        isHidden = false
        configuration?.title = title
        removeAction(identifiedBy: Self.only, for: .primaryActionTriggered)
        addAction(UIAction(identifier: Self.only) { _ in action() }, for: .primaryActionTriggered)
    }

    private static let only = UIAction.Identifier("cc.midgarcorp.passes.only")

    /// Shows that something is under way, and takes no second tap meanwhile.
    @MainActor
    var isWorking: Bool {
        get { configuration?.showsActivityIndicator ?? false }
        set {
            configuration?.showsActivityIndicator = newValue
            isUserInteractionEnabled = !newValue
        }
    }
}

/// A dark page with the ring at its top and a list, or nothing, under it.
@available(iOS 17.0, *)
@MainActor
class PassPageController: UITableViewController {
    static let ground = UIColor(red: 0.016, green: 0.018, blue: 0.03, alpha: 1)
    let hero: PassHeroView

    init(ring: MidgarRingLook, label: String) {
        hero = PassHeroView(ring: ring, label: label)
        super.init(style: .insetGrouped)
        overrideUserInterfaceStyle = .dark
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Self.ground
        tableView.tableHeaderView = hero
        tableView.contentInsetAdjustmentBehavior = .always
        tableView.cellLayoutMarginsFollowReadableWidth = true
        tableView.delaysContentTouches = false
        navigationItem.largeTitleDisplayMode = .never
        let bar = UINavigationBarAppearance()
        bar.configureWithTransparentBackground()
        navigationItem.standardAppearance = bar
        navigationItem.scrollEdgeAppearance = bar
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        fitHero()
    }

    /// A table gives its header no height of its own, so the page works it out whenever its words or its width change.
    func fitHero() {
        let width = tableView.bounds.width
        guard width > 0 else { return }
        hero.fit(in: tableView.bounds.size)
        let height = hero.systemLayoutSizeFitting(CGSize(width: width, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height
        guard hero.frame.size != CGSize(width: width, height: height) else { return }
        hero.frame = CGRect(x: 0, y: 0, width: width, height: height)
        tableView.tableHeaderView = hero
    }

    /// Changes the words and lets the page grow or shrink with them.
    func change(_ words: () -> Void) {
        words()
        guard viewIfLoaded?.window != nil else { return }
        fitHero()
    }

    override func scrollViewDidScroll(_ scrollView: UIScrollView) {
        hero.ring.isOutOfSight = scrollView.contentOffset.y > hero.ring.frame.maxY
    }

    func closes(with title: String? = nil) {
        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .close, primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) })
    }
}

@available(iOS 17.0, *)
extension UIViewController {
    /// Shows a page about passes over whatever is on screen.
    @MainActor
    func presentPassPage(_ page: UIViewController) {
        let navigation = UINavigationController(rootViewController: page)
        navigation.overrideUserInterfaceStyle = .dark
        navigation.modalPresentationStyle = .formSheet
        navigation.view.backgroundColor = PassPageController.ground
        present(navigation, animated: true)
    }
}
#endif
