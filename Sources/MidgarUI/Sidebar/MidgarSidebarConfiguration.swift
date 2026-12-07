import Foundation

/// Which swipes open a shut sidebar. An open one always follows a finger.
public enum MidgarSidebarSwipe: Sendable, Hashable {
    /// From the screen's left edge, or to the right across anywhere on the screen that has nothing of its own to
    /// scroll that way.
    case edgeAndContent
    /// From the screen's left edge only, for a screen whose content follows a finger sideways itself: a globe, a map.
    case edgeOnly
    /// No swipe opens it; the bar button still does.
    case none
}

/// How an app's sidebar behaves. It has no say in how the sidebar looks: that is `MidgarSidebarStyle`'s, read from the
/// app's `MidgarTheme`.
public struct MidgarSidebarConfiguration: Sendable {
    public var swipe: MidgarSidebarSwipe
    /// Whether the sidebar comes a little way out once, the first time it could, so the swipe is found untaught.
    public var peeks: Bool
    /// Where the sidebar remembers that the person has found it. An app that shipped its own sidebar passes its key so
    /// nobody sees the first look twice.
    public var foundKey: String
    /// Where the sidebar keeps which headings are folded.
    public var foldsKey: String
    /// What a locked item needs, as people know it: "Crucible Pro" makes VoiceOver say "Movies, with Crucible Pro".
    public var purchaseName: String?
    /// Whether this launch is staged, a UI test or a scripted walk: no first look is shown or used up. A launch with
    /// `MIDGAR_SIDEBAR` set is always staged.
    public var isStaged: @Sendable () -> Bool
    /// How long the first look stays out instead of its usual moment, for a UI test that cannot look as fast as a person.
    public var peekStay: TimeInterval?

    public init(
        swipe: MidgarSidebarSwipe = .edgeAndContent,
        peeks: Bool = true,
        foundKey: String = "midgar.sidebar.found",
        foldsKey: String = "midgar.sidebar.folds",
        purchaseName: String? = nil,
        isStaged: @escaping @Sendable () -> Bool = { false },
        peekStay: TimeInterval? = nil
    ) {
        self.swipe = swipe
        self.peeks = peeks
        self.foundKey = foundKey
        self.foldsKey = foldsKey
        self.purchaseName = purchaseName
        self.isStaged = isStaged
        self.peekStay = peekStay
    }

    /// What `MIDGAR_SIDEBAR` asks of a debug launch, or nil.
    static var debugRequest: String? {
        #if DEBUG
        ProcessInfo.processInfo.environment["MIDGAR_SIDEBAR"].flatMap { $0.isEmpty ? nil : $0 }
        #else
        nil
        #endif
    }

    var staged: Bool {
        Self.debugRequest != nil || isStaged()
    }
}

/// What a sidebar remembers across launches: whether the person has found it, and which headings they folded.
struct MidgarSidebarMemory {
    let defaults: MidgarDefaults
    let configuration: MidgarSidebarConfiguration

    init(configuration: MidgarSidebarConfiguration, defaults: UserDefaults = .standard) {
        self.configuration = configuration
        self.defaults = MidgarDefaults(defaults)
    }

    /// Whether the first look is still owed: once per install, until it has shown or the person opened the sidebar.
    var owesFirstLook: Bool {
        configuration.peeks && !defaults.store.bool(forKey: configuration.foundKey) && !configuration.staged
    }

    /// The person has seen or opened the sidebar. A staged launch remembers nothing, so a device used for a scripted
    /// walk keeps its own first look.
    func found() {
        guard !configuration.staged, !defaults.store.bool(forKey: configuration.foundKey) else { return }
        defaults.store.set(true, forKey: configuration.foundKey)
    }

    var folded: Set<String> {
        Set(defaults.store.stringArray(forKey: configuration.foldsKey) ?? [])
    }

    func set(_ section: String, folded isFolded: Bool) {
        var all = folded
        if isFolded { all.insert(section) } else { all.remove(section) }
        defaults.store.set(all.sorted(), forKey: configuration.foldsKey)
    }
}
