import Foundation
#if os(iOS)
import UIKit
#endif

/// A card of the app's own that stands still at the panel's foot while the list scrolls above it, in reach wherever
/// the list is: the way to write to the person behind the app. It draws itself and keeps itself up to date, so two of
/// the same title are the same card.
public struct MidgarSidebarStanding: Hashable, Sendable {
    /// The name of the card, for the lock and for tests; VoiceOver reads what the card itself says.
    public var title: String

    #if os(iOS)
    /// Makes the card, which calls what it is handed when it is tapped.
    public typealias Making = @MainActor @Sendable (_ follow: @escaping @MainActor () -> Void) -> UIView

    let make: Making

    public init(title: String, make: @escaping Making) {
        self.title = title
        self.make = make
    }
    #else
    public init(title: String) {
        self.title = title
    }
    #endif

    public static func == (one: MidgarSidebarStanding, other: MidgarSidebarStanding) -> Bool {
        one.title == other.title
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(title)
    }
}

#if os(iOS)
/// Holds the standing card at the panel's foot, made once and kept while the sidebar lists it. Its text stops growing at
/// the largest standard size, as a tab bar's does, so it never takes the panel from the list; held down at an
/// accessibility size it shows its name large.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarFoot: UIView {
    private(set) var item: MidgarSidebarItem?
    private var card: UIView?

    init() {
        super.init(frame: .zero)
        maximumContentSizeCategory = .extraExtraExtraLarge
        addInteraction(UILargeContentViewerInteraction())
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Shows `item`'s card, or nothing, and tells whether the foot is taken. `follow` runs when the card is tapped.
    func show(_ item: MidgarSidebarItem?, follow: @escaping @MainActor () -> Void) -> Bool {
        guard case .standing(let standing) = item?.kind, let item else {
            card?.removeFromSuperview()
            card = nil
            self.item = nil
            isHidden = true
            return false
        }
        isHidden = false
        guard self.item?.id != item.id || self.item?.kind != item.kind else { return true }
        self.item = item
        card?.removeFromSuperview()
        let made = standing.make(follow)
        made.showsLargeContentViewer = true
        made.largeContentTitle = standing.title
        made.accessibilityIdentifier = "sidebar.\(item.id)"
        made.translatesAutoresizingMaskIntoConstraints = false
        addSubview(made)
        NSLayoutConstraint.activate([
            made.topAnchor.constraint(equalTo: topAnchor),
            made.bottomAnchor.constraint(equalTo: bottomAnchor),
            made.leadingAnchor.constraint(equalTo: leadingAnchor),
            made.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        card = made
        return true
    }
}
#endif
