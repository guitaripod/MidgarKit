#if os(iOS)
import LinkPresentation
import MidgarUI
import UIKit

/// What the pages about passes and gifts do alike: ask who it is for, share the link, and list what was sent.
@available(iOS 17.0, *)
extension PassPageController {
    /// Shows the form over the page. A link goes on to the share sheet, and what is paid for but not ready is said on the page.
    func presentPassForm(_ form: PassForm, titled title: String) {
        let page = PassSendViewController(form) { [weak self] answer in
            self?.dismiss(animated: true) {
                switch answer {
                case .link(let link): self?.share(link, titled: title, from: self?.hero.primary)
                case .paid(let words): self?.change { self?.hero.complain(words) }
                case .problem, .nothing: break
                }
            }
        }
        let navigation = UINavigationController(rootViewController: page)
        navigation.overrideUserInterfaceStyle = .dark
        navigation.sheetPresentationController?.detents = [.medium(), .large()]
        navigation.sheetPresentationController?.prefersGrabberVisible = true
        present(navigation, animated: true)
    }

    func share(_ link: URL, titled title: String, from anchor: UIView?) {
        let sheet = UIActivityViewController(activityItems: [PassShareItem(link, title: title)], applicationActivities: nil)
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

extension UITableViewCell {
    /// Who something was sent to, and what came of it. `isLit` marks a line that asks for a tap.
    @MainActor
    func show(_ name: String, _ line: String, isLit: Bool) {
        var content = UIListContentConfiguration.subtitleCell()
        content.text = name
        content.secondaryText = line
        content.textProperties.color = .white
        content.secondaryTextProperties.color = isLit ? MidgarTheme.current.uiAccent : UIColor(white: 1, alpha: 0.62)
        content.textToSecondaryTextVerticalPadding = 3
        contentConfiguration = content
        var ground = UIBackgroundConfiguration.listGroupedCell()
        ground.backgroundColor = UIColor(white: 1, alpha: 0.07)
        backgroundConfiguration = ground
        selectionStyle = isLit ? .default : .none
    }
}

/// A pass or a gift in the share sheet: the link, with the app's icon and what it is beside it.
nonisolated final class PassShareItem: NSObject, UIActivityItemSource {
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
