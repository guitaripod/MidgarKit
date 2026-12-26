#if os(iOS)
import MidgarOffers
import MidgarUI
import UIKit

/// Asks who a pass is for and how the giver signs it, both of which may stay empty, and makes the pass.
@available(iOS 17.0, *)
@MainActor
final class PassSendViewController: UIViewController, UITextFieldDelegate {
    private let friend = PassSendViewController.field(PassStrings.name, content: .name)
    private let giver = PassSendViewController.field(PassStrings.yourName, content: .givenName)
    private let problem = PassSendViewController.note("")
    private let button: UIButton
    private let make: (String?, String?) async throws(MidgarPassProblem) -> URL?
    private let onLink: (URL) -> Void

    /// - Parameters:
    ///   - signature: How the giver signed last time.
    ///   - make: Makes the pass for a friend, signed, and returns its link.
    init(signature: String?, make: @escaping (String?, String?) async throws(MidgarPassProblem) -> URL?, onLink: @escaping (URL) -> Void) {
        self.make = make
        self.onLink = onLink
        var configuration = UIButton.Configuration.filled()
        configuration.cornerStyle = .capsule
        configuration.title = PassStrings.send
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 15, leading: 22, bottom: 15, trailing: 22)
        configuration.baseBackgroundColor = MidgarTheme.current.uiAccent
        configuration.baseForegroundColor = MidgarTheme.current.accent.ink.uiColor
        button = UIButton(configuration: configuration)
        super.init(nibName: nil, bundle: nil)
        giver.text = signature
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PassPageController.ground
        navigationItem.title = PassStrings.whoFor
        navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) })
        problem.textColor = UIColor(red: 1, green: 0.72, blue: 0.42, alpha: 1)
        problem.isHidden = true
        friend.returnKeyType = .next
        giver.returnKeyType = .done
        [friend, giver].forEach { $0.delegate = self }
        button.addAction(UIAction { [weak self] _ in self?.send() }, for: .primaryActionTriggered)

        let column = UIStackView(arrangedSubviews: [friend, Self.note(PassStrings.onlyYou), giver, Self.note(PassStrings.theyRead), problem, button])
        column.axis = .vertical
        column.spacing = 8
        column.setCustomSpacing(22, after: column.arrangedSubviews[1])
        column.setCustomSpacing(22, after: column.arrangedSubviews[3])
        column.setCustomSpacing(18, after: problem)
        let scroll = UIScrollView()
        scroll.keyboardDismissMode = .interactive
        for (child, parent) in [(scroll, view!), (column, scroll)] {
            child.translatesAutoresizingMaskIntoConstraints = false
            parent.addSubview(child)
        }
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            column.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 20),
            column.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -20),
            column.centerXAnchor.constraint(equalTo: scroll.frameLayoutGuide.centerXAnchor),
            column.widthAnchor.constraint(lessThanOrEqualToConstant: 460),
            column.leadingAnchor.constraint(greaterThanOrEqualTo: view.layoutMarginsGuide.leadingAnchor),
            {
                let width = column.widthAnchor.constraint(equalTo: view.layoutMarginsGuide.widthAnchor)
                width.priority = .defaultHigh
                return width
            }()
        ])
    }

    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        friend.becomeFirstResponder()
    }

    func textFieldShouldReturn(_ field: UITextField) -> Bool {
        if field === friend { giver.becomeFirstResponder() } else { field.resignFirstResponder() }
        return true
    }

    private func send() {
        guard !button.isWorking else { return }
        button.isWorking = true
        view.endEditing(true)
        problem.isHidden = true
        Task {
            do throws(MidgarPassProblem) {
                guard let link = try await make(friend.text, giver.text) else { throw .trouble }
                onLink(link)
            } catch {
                problem.text = PassStrings.problem(error, app: PassHost.name)
                problem.isHidden = false
                UIAccessibility.post(notification: .announcement, argument: problem.text)
            }
            button.isWorking = false
        }
    }

    private static func field(_ placeholder: String, content: UITextContentType) -> UITextField {
        let field = PassField()
        field.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.foregroundColor: UIColor(white: 1, alpha: 0.45)])
        field.accessibilityLabel = placeholder
        field.font = MidgarTheme.current.uiFont(.body)
        field.adjustsFontForContentSizeCategory = true
        field.textColor = .white
        field.textContentType = content
        field.autocapitalizationType = .words
        field.clearButtonMode = .whileEditing
        field.backgroundColor = UIColor(white: 1, alpha: 0.08)
        field.layer.cornerRadius = 14
        field.layer.cornerCurve = .continuous
        return field
    }

    private static func note(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = MidgarTheme.current.uiFont(.footnote)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = UIColor(white: 1, alpha: 0.6)
        label.numberOfLines = 0
        return label
    }
}

/// A field with room around its words.
private final class PassField: UITextField {
    private static let room = UIEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)

    override func textRect(forBounds bounds: CGRect) -> CGRect { super.textRect(forBounds: bounds.inset(by: Self.room)) }
    override func editingRect(forBounds bounds: CGRect) -> CGRect { super.editingRect(forBounds: bounds.inset(by: Self.room)) }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width, height: ceil(font?.lineHeight ?? 20) + Self.room.top + Self.room.bottom)
    }
}
#endif
