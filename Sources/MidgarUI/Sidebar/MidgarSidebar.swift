#if canImport(UIKit) && os(iOS)
import MidgarCore
import MidgarStage
import UIKit

/// The iPad's sidebar on an iPhone: a panel of glass that a swipe to the right pulls over the first screen of the app's
/// stack in front, from the screen's left edge or from anywhere there that has nothing of its own to scroll that way,
/// and that the bar button opens too. A screen further in keeps the swipe for going back.
///
/// The panel follows the finger point for point, gives way with growing resistance past open, and leaves the finger at
/// the finger's own speed on a spring, so a flick throws it and a slow drag sets it down; a touch catches it in flight.
/// It lands with a thud as hard as it was thrown. A swipe back, a tap beside it, an item or VoiceOver's escape shuts it.
/// A window with a sidebar of the system's own has that one instead.
///
/// The first time the app's first screen rests in front of someone who has never opened it, the panel comes a little
/// way out and goes back by itself, once, so the swipe is found without being taught.
///
/// An app owns one per window: it gives it a delegate that says what it lists and where its items go, calls `install()`
/// once the host's view has loaded, `warm()` and `peekWhenDue()` once it has appeared, `widthChanged()` when the
/// window's width class changes, `leave()` when it goes somewhere by its own hand, and `reload()` when what it lists has
/// changed. How it looks is `MidgarSidebarStyle`'s and the app's `MidgarTheme`'s.
@available(iOS 17.0, *)
@MainActor
public final class MidgarSidebar: NSObject {
    public let configuration: MidgarSidebarConfiguration
    public weak var delegate: (any MidgarSidebarDelegate)?
    /// The screen's own leading items the button was last put in front of, by navigation item.
    private let leadingItemsBehindButton = NSMapTable<UINavigationItem, NSArray>.weakToStrongObjects()
    /// Every button this sidebar made, whatever identifier each carries, so `offerButton` knows its own.
    private let buttons = NSHashTable<UIBarButtonItem>.weakObjects()

    weak var host: UIViewController?
    /// The same sidebar standing in a split view's own column, while the app shows one.
    weak var column: MidgarSidebarColumn?
    let memory: MidgarSidebarMemory
    let edgePan = UIScreenEdgePanGestureRecognizer()
    let pan = UIPanGestureRecognizer()
    var overlay: MidgarSidebarOverlayView?
    var animator: UIViewPropertyAnimator? {
        didSet { keepPace() }
    }
    var landing: Task<Void, Never>?
    var peekWait: Task<Void, Never>?
    var peekReturn: Task<Void, Never>?
    var place: CGFloat = 0
    var takenAt: CGFloat = 0
    var isDragging = false {
        didSet { keepPace() }
    }
    let pace = MidgarSidebarPace()
    /// Whether the panel is anywhere but shut and at rest. The overlay itself is never hidden: shut, it sits past the
    /// screen's edge already drawn, so a swipe has nothing to draw before its first frame.
    var isShown = false
    weak var touched: UIView?
    #if DEBUG
    var debugRequestRan = false
    var probe: MidgarSidebarDragProbe?
    #endif

    /// Whether the panel is open or on its way there.
    public private(set) var headsOpen = false

    /// The accessibility identifier of the bar button.
    public static let buttonIdentifier = "sidebar.button"
    /// What VoiceOver calls the button, for a screen that draws its own.
    public static var buttonLabel: String { MidgarUIStrings.sidebar }

    public init(host: UIViewController, configuration: MidgarSidebarConfiguration = MidgarSidebarConfiguration()) {
        self.host = host
        self.configuration = configuration
        memory = MidgarSidebarMemory(configuration: configuration)
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(themeDidChange), name: MidgarTheme.didChange, object: nil)
    }

    /// The panel was drawn ahead in the old theme's colours: it is drawn again, shut, in the new one.
    @objc private func themeDidChange() {
        column?.rebuild()
        guard let old = overlay else { return }
        if isShown { shutNow() }
        old.removeFromSuperview()
        overlay = nil
        _ = makeOverlay()
    }

    /// Starts listening for the swipe that opens the sidebar.
    public func install() {
        guard let view = host?.view, edgePan.view == nil else { return }
        faceLeadingEdge()
        for recognizer in [edgePan, pan] {
            recognizer.addTarget(self, action: #selector(dragged(_:)))
            recognizer.delegate = self
            recognizer.maximumNumberOfTouches = 1
            view.addGestureRecognizer(recognizer)
        }
    }

    /// Takes the sidebar out of its host at once: the swipe stops listening and the panel is gone.
    public func uninstall() {
        halt()
        peekWait?.cancel()
        peekWait = nil
        isDragging = false
        for recognizer in [edgePan, pan] {
            recognizer.view?.removeGestureRecognizer(recognizer)
            recognizer.removeTarget(self, action: nil)
        }
        #if DEBUG
        probe?.stop()
        probe = nil
        #endif
        overlay?.removeFromSuperview()
        overlay = nil
        isShown = false
        headsOpen = false
    }

    /// Whether this window has the sidebar at all: one with a sidebar of the system's own has that instead.
    public var isAvailable: Bool {
        guard let delegate, host != nil else { return false }
        return !delegate.sidebarYieldsToSystem(self)
    }

    /// Builds the panel ahead of the first swipe, so that swipe has nothing to wait for.
    public func warm() {
        faceLeadingEdge()
        guard isAvailable, overlay == nil else { return }
        _ = makeOverlay()
        #if DEBUG
        runDebugRequest()
        #endif
    }

    public func toggle() {
        headsOpen ? close() : open()
    }

    public func open() {
        guard isShown || canOpen else { return }
        memory.found()
        _ = bringUp()
        MidgarHaptics.shared.readyThud()
        settle(open: true, velocity: 0)
    }

    public func close(animated: Bool = true) {
        guard isShown else { return }
        if animated {
            settle(open: false, velocity: 0)
        } else {
            shutNow()
        }
    }

    /// The window is going somewhere the sidebar did not send it, so an open panel is gone at once.
    public func leave() {
        guard isShown, headsOpen else { return }
        shutNow()
    }

    /// The window changed width: one that now has the system's sidebar loses this one.
    public func widthChanged() {
        guard !isAvailable, isShown else { return }
        shutNow()
    }

    /// What the sidebar lists has changed: a panel at rest shows it now, and one in a hand or in flight when it lands.
    public func reload() {
        column?.reload()
        guard let overlay, !isDragging, animator == nil else { return }
        refresh(overlay.panel)
    }

    /// +1 where the panel opens from the left edge, -1 where it opens from the right, as it does in a right-to-left
    /// language: what a finger's sideways movement is multiplied by to say how far it went toward open.
    var forward: CGFloat {
        if let overlay { return overlay.forward }
        return host?.view.effectiveUserInterfaceLayoutDirection == .rightToLeft ? -1 : 1
    }

    /// Listens for the edge swipe on the screen's leading edge, the right one in a right-to-left language.
    private func faceLeadingEdge() {
        edgePan.edges = forward > 0 ? .left : .right
    }

    /// Holds the display at its fastest while the panel is in a hand or on a spring.
    private func keepPace() {
        pace.keep(isDragging || animator != nil, on: host?.view.window?.windowScene?.screen)
    }

    /// The screen in front, when the sidebar may open over it.
    var front: UIViewController? {
        guard let front = delegate?.sidebarFront(self), front.transitionCoordinator == nil,
              front.navigationController?.transitionCoordinator == nil else { return nil }
        return front
    }

    /// A first screen is in front with nothing over it.
    var canOpen: Bool {
        isAvailable && host?.presentedViewController == nil && front != nil
    }

    var motion: MidgarDrawerMotion {
        MidgarDrawerMotion(travel: Double(overlay?.travel ?? 1))
    }

    @objc private func dragged(_ recognizer: UIPanGestureRecognizer) {
        guard let view = host?.view else { return }
        switch recognizer.state {
        case .began:
            recognizer.setTranslation(.zero, in: view)
            take()
        case .changed:
            move(by: recognizer.translation(in: view).x * forward)
        case .ended:
            release(velocity: recognizer.velocity(in: view).x * forward)
        case .cancelled, .failed:
            guard isDragging else { return }
            isDragging = false
            settle(open: headsOpen, velocity: 0)
        default:
            break
        }
    }

    /// A finger takes the panel where it is, at rest or in flight.
    func take() {
        memory.found()
        _ = bringUp()
        halt()
        takenAt = place
        isDragging = true
        MidgarHaptics.shared.readyThud()
    }

    /// Follows a finger that has moved `translation` points toward open since it took the panel.
    func move(by translation: CGFloat) {
        guard isDragging else { return }
        put(CGFloat(motion.place(from: Double(takenAt), translation: Double(translation))))
    }

    /// Lets the panel go at `velocity`, in points a second toward open.
    func release(velocity: CGFloat) {
        guard isDragging else { return }
        isDragging = false
        settle(open: motion.opens(place: Double(place), velocity: Double(velocity)), velocity: velocity)
    }

    func put(_ newPlace: CGFloat) {
        place = newPlace
        overlay?.place = newPlace
    }

    /// Stops a spring where the panel is, so whatever comes next starts from there.
    func halt() {
        landing?.cancel()
        landing = nil
        peekReturn?.cancel()
        peekReturn = nil
        guard let animator, let overlay else { return }
        self.animator = nil
        guard animator.state == .active else { return }
        animator.stopAnimation(true)
        put(CGFloat(motion.place(offset: Double(overlay.panel.transform.tx * overlay.forward))))
    }

    /// Sends the panel to open or shut on a spring that starts at `velocity`, the finger's, in points a second.
    func settle(open: Bool, velocity: CGFloat) {
        guard let overlay else { return }
        halt()
        let motion = motion
        let target: CGFloat = open ? 1 : 0
        let start = motion.springStart(from: Double(place), to: Double(target), velocity: Double(velocity))
        let bounce = open && !UIAccessibility.isReduceMotionEnabled ? MidgarSidebarStyle.openBounce : 0
        let duration = open ? MidgarSidebarStyle.openDuration : MidgarSidebarStyle.closeDuration
        let spring = UISpringTimingParameters(duration: duration, bounce: bounce, initialVelocity: CGVector(dx: start, dy: 0))
        let animator = UIViewPropertyAnimator(duration: duration, timingParameters: spring)
        animator.addAnimations { overlay.place = target }
        animator.addCompletion { [weak self] position in
            guard position == .end else { return }
            self?.landed(open: open)
        }
        if open {
            feelTheLanding(after: motion.arrival(from: Double(place), to: 1, velocity: Double(velocity)), velocity: velocity)
        }
        setHeading(open)
        place = target
        self.animator = animator
        animator.startAnimation()
    }

    /// The thud of the panel reaching open, when it gets there, harder the faster it was thrown.
    private func feelTheLanding(after delay: TimeInterval, velocity: CGFloat) {
        let strength = MidgarSidebarStyle.thudBase + min(abs(velocity) / MidgarSidebarStyle.thudFullSpeed, MidgarSidebarStyle.thudExtra)
        landing = Task {
            try? await Task.sleep(for: .seconds(MidgarFilmPace.stretched(delay)))
            guard !Task.isCancelled else { return }
            MidgarHaptics.shared.thud(strength: Double(strength))
        }
    }

    /// A panel on its way out lets touches through at once and gives VoiceOver and the keyboard the screen back; one on
    /// its way in takes touches and VoiceOver, and the keyboard once it rests.
    private func setHeading(_ open: Bool) {
        guard let overlay else { return }
        let changed = headsOpen != open
        headsOpen = open
        overlay.isUserInteractionEnabled = open
        overlay.takesTapsBeside = open
        overlay.accessibilityViewIsModal = open
        overlay.accessibilityElementsHidden = !open
        if !open, overlay.isFirstResponder {
            overlay.resignFirstResponder()
        }
        guard changed, !open else { return }
        let screen = delegate?.sidebarFront(self)
        UIAccessibility.post(notification: .screenChanged, argument: screen?.navigationController?.navigationBar ?? screen?.view)
    }

    private func landed(open: Bool) {
        animator = nil
        guard let overlay else { return }
        if open {
            takeKeyboard(overlay)
            UIAccessibility.post(notification: .screenChanged, argument: overlay.panel.firstElement)
            overlay.panel.cameToRest()
            delegate?.sidebarDidOpen(self)
        } else {
            isShown = false
            overlay.isUserInteractionEnabled = false
            delegate?.sidebarDidClose(self)
        }
        refresh(overlay.panel)
    }

    /// The open panel holds the keyboard, so Escape shuts it. It takes it once it rests rather than as it sets off: the
    /// first time an app makes a view first responder costs a frame and more on an older phone (24 ms on an iPhone XS),
    /// which on a still panel nobody sees.
    private func takeKeyboard(_ overlay: MidgarSidebarOverlayView) {
        guard headsOpen, !overlay.isFirstResponder else { return }
        overlay.becomeFirstResponder()
    }

    func shutNow() {
        let wasShown = isShown
        halt()
        isDragging = false
        put(0)
        setHeading(false)
        isShown = false
        overlay.map { refresh($0.panel) }
        if wasShown { delegate?.sidebarDidClose(self) }
    }

    /// The overlay, in front of everything in the host. What it lists was read when it last came to rest, so nothing is
    /// read or laid out as a swipe begins; it is read again once the panel lands.
    func bringUp() -> MidgarSidebarOverlayView {
        let overlay = overlay ?? makeOverlay()
        if !isShown {
            isShown = true
            delegate?.sidebarWillShow(self)
            host?.view.window?.endEditing(true)
        }
        overlay.isUserInteractionEnabled = true
        overlay.panel.stand(on: delegate?.sidebarStandingItem(self))
        host?.view.bringSubviewToFront(overlay)
        return overlay
    }

    private func makeOverlay() -> MidgarSidebarOverlayView {
        let bounds = host?.view.bounds ?? .zero
        let overlay = MidgarSidebarOverlayView(frame: bounds, memory: memory, purchaseName: configuration.purchaseName)
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.isUserInteractionEnabled = false
        overlay.accessibilityElementsHidden = true
        overlay.onDismiss = { [weak self] in self?.close() }
        overlay.touchWatch.onDown = { [weak self] in self?.caught() }
        overlay.touchWatch.onUp = { [weak self] in self?.letGo() }
        overlay.panel.onSelect = { [weak self] item in self?.handOver { $0.sidebar($1, didSelect: item) } }
        overlay.panel.onLocked = { [weak self] item in self?.handOver { $0.sidebar($1, didSelectLocked: item) } }
        overlay.panel.onHeader = { [weak self] in self?.handOver { $0.sidebarDidSelectHeader($1) } }
        overlay.panel.onFooter = { [weak self] in self?.handOver { $0.sidebarDidSelectFooter($1) } }
        feed(overlay.panel)
        host?.view.addSubview(overlay)
        self.overlay = overlay
        refresh(overlay.panel)
        overlay.layoutIfNeeded()
        return overlay
    }

    /// Gives `panel` its pictures, its moving views and its floor's music from the app.
    func feed(_ panel: MidgarSidebarPanel) {
        panel.floorSound = { [weak self] in
            guard let self else { return nil }
            return delegate?.sidebarFloorSound(self)
        }
        panel.images = { [weak self] art in
            guard let self, let delegate else { return nil }
            return await delegate.sidebar(self, imageFor: art)
        }
        panel.liveViews = { [weak self] art in
            guard let self, let delegate else { return nil }
            return delegate.sidebar(self, liveViewFor: art)
        }
    }

    func refresh(_ panel: MidgarSidebarPanel) {
        guard let delegate else { return }
        panel.show(delegate.sidebarContent(self), standingOn: delegate.sidebarStandingItem(self))
    }

    /// Starts the panel on its way out and tells the delegate on the next turn of the run loop, so the panel is already
    /// moving while the screen it leaves for is built.
    private func handOver(_ tell: @escaping @MainActor (any MidgarSidebarDelegate, MidgarSidebar) -> Void) {
        close()
        DispatchQueue.main.async { [weak self] in
            guard let self, let delegate else { return }
            tell(delegate, self)
        }
    }

    /// A new button that opens and shuts the sidebar, for one screen's bar, since a bar item sits in one bar only. On
    /// Liquid Glass it keeps a glass circle of its own beside the screen's leading items rather than sharing theirs.
    public func barButtonItem(identifier: String = MidgarSidebar.buttonIdentifier) -> UIBarButtonItem {
        let item = UIBarButtonItem(image: UIImage(systemName: "sidebar.leading"), primaryAction: UIAction { [weak self] _ in
            MidgarHaptics.shared.selection()
            self?.toggle()
        })
        item.title = MidgarUIStrings.sidebar
        item.accessibilityLabel = MidgarUIStrings.sidebar
        item.accessibilityIdentifier = identifier
        if #available(iOS 26.0, *) {
            item.sharesBackground = false
        }
        buttons.add(item)
        return item
    }

    /// Gives `screen` the button at the leading end of its bar when it is the first screen of its stack in a window
    /// with this sidebar, and takes it away when it no longer is. Leading items of the screen's own, a title menu or a
    /// filter, stay where they were, just after the button, as an iPad's sidebar button sits in front of them; a
    /// screen that sets its leading items again is offered the button again.
    public func offerButton(on screen: UIViewController) {
        let item = screen.navigationItem
        let shown = item.leftBarButtonItems ?? []
        let ours = shown.first { buttons.contains($0) }
        let own = ownLeadingItems(of: item, shown: shown, buttonShown: ours != nil)
        let wanted = wantsButton(screen) ? [ours ?? barButtonItem()] + own : own
        if wanted.count > own.count {
            leadingItemsBehindButton.setObject(own as NSArray, forKey: item)
        } else {
            leadingItemsBehindButton.removeObject(forKey: item)
        }
        guard wanted.map(ObjectIdentifier.init) != shown.map(ObjectIdentifier.init) else { return }
        item.leftBarButtonItems = wanted.isEmpty ? nil : wanted
    }

    /// The leading items the screen means to show, without the button. `leftBarButtonItem`'s setter replaces the
    /// first item, which is the button, and leaves the rest: a screen that set one item where the button stood in
    /// front of the items it had meant that item in place of its first.
    private func ownLeadingItems(of item: UINavigationItem, shown: [UIBarButtonItem], buttonShown: Bool) -> [UIBarButtonItem] {
        let own = shown.filter { !buttons.contains($0) }
        guard !buttonShown, let behind = leadingItemsBehindButton.object(forKey: item) as? [UIBarButtonItem],
              own.count == behind.count + 1, own.dropFirst().elementsEqual(behind, by: ===) else { return own }
        return [own[0]] + behind.dropFirst()
    }

    private func wantsButton(_ screen: UIViewController) -> Bool {
        guard isAvailable, let navigation = screen.navigationController, navigation.viewControllers.first === screen else { return false }
        var ancestor: UIViewController? = navigation
        while let current = ancestor {
            if current === host { return true }
            ancestor = current.parent
        }
        return false
    }
}
#endif
