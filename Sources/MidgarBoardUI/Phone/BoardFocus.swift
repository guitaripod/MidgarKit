#if os(iOS) || os(visionOS)
import UIKit

/// Where a screen reader or Switch Control is on the page, and what it is told. Whatever goes away under it leads it on to what came in its place, and whatever comes elsewhere is only read out.
@MainActor
enum BoardFocus {
    /// What it rests on. A test puts something else here.
    static var current: () -> Any? = {
        UIAccessibility.focusedElement(using: .notificationVoiceOver) ?? UIAccessibility.focusedElement(using: .notificationSwitchControl)
    }

    /// How it is told. A test listens here.
    static var post: (UIAccessibility.Notification, Any?) -> Void = { notification, argument in
        UIAccessibility.post(notification: notification, argument: argument)
    }

    static func rests(in view: UIView) -> Bool {
        (current() as? UIView)?.isDescendant(of: view) == true
    }

    /// Which of these views it rests in.
    static func place<ID: Hashable>(in views: [ID: UIView]) -> ID? {
        guard let focus = current() as? UIView else {
            return nil
        }
        return views.first { focus.isDescendant(of: $0.value) }?.key
    }

    /// Has it read something out, wherever it is.
    static func say(_ words: String) {
        if !words.isEmpty {
            post(.announcement, words)
        }
    }

    /// Leads it to the first thing it can read in a view.
    static func move(to view: UIView?, on notification: UIAccessibility.Notification = .layoutChanged) {
        post(notification, view.map { first(in: $0) ?? $0 })
    }

    /// The first thing in a view that is read, from top to bottom.
    static func first(in view: UIView) -> UIView? {
        guard !view.isHidden else {
            return nil
        }
        guard !view.isAccessibilityElement else {
            return view
        }
        let parts = (view as? UIStackView)?.arrangedSubviews ?? view.subviews
        return parts.lazy.compactMap { first(in: $0) }.first
    }
}
#endif
