#if canImport(UIKit) && os(iOS)
import MidgarStage
import UIKit

/// What an app tells its sidebar and hears back from it. The sidebar asks for its content only while it is at rest,
/// never as a swipe begins, and hands a selection over once the panel is already on its way out.
@available(iOS 17.0, *)
@MainActor
public protocol MidgarSidebarDelegate: AnyObject {
    func sidebarContent(_ sidebar: MidgarSidebar) -> MidgarSidebarContent
    /// The id of the item that stands for where the person is, marked in the list; nil marks none.
    func sidebarStandingItem(_ sidebar: MidgarSidebar) -> String?
    /// The screen in front while the sidebar may open over it: the first screen of its stack, at rest, with nothing
    /// presented over it. Nil anywhere else, which leaves the swipe to going back.
    func sidebarFront(_ sidebar: MidgarSidebar) -> UIViewController?
    func sidebar(_ sidebar: MidgarSidebar, didSelect item: MidgarSidebarItem)
    /// A tap on an item that needs a purchase: offer it, leading with `item`, and go where the item goes once bought.
    func sidebar(_ sidebar: MidgarSidebar, didSelectLocked item: MidgarSidebarItem)
    func sidebarDidSelectHeader(_ sidebar: MidgarSidebar)
    func sidebarDidSelectFooter(_ sidebar: MidgarSidebar)

    /// Whether the window has a sidebar of the system's own, which this one then yields to. See
    /// `MidgarSidebar.systemSidebarRule` and `MidgarSidebar.padRule`.
    func sidebarYieldsToSystem(_ sidebar: MidgarSidebar) -> Bool
    /// Which swipes open the sidebar over the screen in front.
    func sidebarSwipe(_ sidebar: MidgarSidebar) -> MidgarSidebarSwipe
    /// Whether `view`, under the finger, follows a sideways swipe itself and so keeps it. Scroll views that can go left,
    /// sliders and switches already do.
    func sidebar(_ sidebar: MidgarSidebar, keepsSwipeAt view: UIView) -> Bool
    /// Whether the screen in front is ready for the first look: loaded, and nothing under a finger.
    func sidebarCanPeek(_ sidebar: MidgarSidebar) -> Bool
    /// The first of the panel is about to show, under a finger, from the button or for a peek. Whatever moves on it can
    /// begin now and be under way by the time it is seen. A finger may be waiting, so nothing long belongs here.
    func sidebarWillShow(_ sidebar: MidgarSidebar)
    /// The panel came to rest open.
    func sidebarDidOpen(_ sidebar: MidgarSidebar)
    /// The panel is shut again, landed or put away at once.
    func sidebarDidClose(_ sidebar: MidgarSidebar)
    /// The picture for `art`, when the sidebar shows something that has one.
    func sidebar(_ sidebar: MidgarSidebar, imageFor art: MidgarSidebarArt) async -> UIImage?
    /// A view that stands in a shelf's place, behind a window's glass or across the panel's top as its canopy, instead of the picture for `art`, for a
    /// picture that moves: it fills the place, under the place's own rounded corners, for as long as the place shows
    /// that art, and the picture stays out of sight behind it. Asked once each time a place starts showing an art; nil
    /// keeps the picture.
    func sidebar(_ sidebar: MidgarSidebar, liveViewFor art: MidgarSidebarArt) -> UIView?
    /// The music that plays, for a floor lit by a ``MidgarHeroLook/Atmosphere/spectrum`` look. Asked thirty times a
    /// second while that floor draws and never otherwise, so the app can do the listening only then; nil is silence.
    func sidebarFloorSound(_ sidebar: MidgarSidebar) -> MidgarHeroSound?
}

@available(iOS 17.0, *)
extension MidgarSidebarDelegate {
    public func sidebarYieldsToSystem(_ sidebar: MidgarSidebar) -> Bool { false }
    public func sidebarSwipe(_ sidebar: MidgarSidebar) -> MidgarSidebarSwipe { sidebar.configuration.swipe }
    public func sidebar(_ sidebar: MidgarSidebar, keepsSwipeAt view: UIView) -> Bool { false }
    public func sidebarCanPeek(_ sidebar: MidgarSidebar) -> Bool { true }
    public func sidebarWillShow(_ sidebar: MidgarSidebar) {}
    public func sidebarDidOpen(_ sidebar: MidgarSidebar) {}
    public func sidebarDidClose(_ sidebar: MidgarSidebar) {}
    public func sidebar(_ sidebar: MidgarSidebar, imageFor art: MidgarSidebarArt) async -> UIImage? { nil }
    public func sidebar(_ sidebar: MidgarSidebar, liveViewFor art: MidgarSidebarArt) -> UIView? { nil }
    public func sidebarFloorSound(_ sidebar: MidgarSidebar) -> MidgarHeroSound? { nil }
}

@available(iOS 17.0, *)
extension MidgarSidebar {
    /// Whether the system gives a window a sidebar of its own: a wide one on an iPad, and from iOS 27 a wide one on an
    /// iPhone too, as a large phone on its side and the iPhone Duo's inner display are. For an app whose tab bar
    /// controller runs `.tabSidebar`, or whose root is a split view that shows columns when wide.
    public static func systemSidebarRule(_ traits: UITraitCollection) -> Bool {
        guard traits.horizontalSizeClass == .regular else { return false }
        if #available(iOS 27.0, *) { return true }
        return traits.userInterfaceIdiom == .pad // duo-audit:ignore which windows the system gives a sidebar, not layout
    }

    /// Whether this is an iPad: for an app whose iPad has its own layout and whose phone always has this sidebar.
    public static func padRule(_ traits: UITraitCollection) -> Bool {
        traits.userInterfaceIdiom == .pad // duo-audit:ignore the drawer is the phone's; the iPad keeps its own layout
    }
}
#endif
