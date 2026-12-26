#if canImport(UIKit) && (os(iOS) || os(visionOS))
import MidgarOffers
import MidgarUI
import UIKit

/// Brings the offer that has the ribbon to an app's first screen. One line in its `viewDidLoad` is all an app adds:
///
/// ```swift
/// MidgarOfferRibbon.attach(to: self) { [weak self] _ in self?.showPaywall(from: "ribbon") }
/// ```
///
/// The ribbon is a part of that screen, under its bar: a screen at the top of its content slides down to make room for it, a pushed screen or a player lies over it, and it is gone when the screen is. It scrolls with the content and folds away. When it may come out at all is decided by `MidgarOffers`, from the campaign and from what this person has.
@MainActor
public final class MidgarOfferRibbon: UIViewController {
    private static let widest: CGFloat = 560
    private static let gap: CGFloat = 8
    private static let margin: CGFloat = 12
    /// How far the screen scrolls before the ribbon folds away.
    private static let fold: CGFloat = 36

    private weak var screen: UIViewController?
    private weak var header: UIView?
    private weak var ribbon: MidgarOfferRibbonView?
    private var prepared: MidgarOfferRibbonView?
    private var room: (any MidgarOfferRibbonMakingRoom)?
    private let isGoodMoment: @MainActor () -> Bool
    private let openPlans: @MainActor (MidgarOffer) -> Void
    private let makeRoom: (@MainActor (CGFloat, Bool) -> Void)?
    private var scrolling: NSKeyValueObservation?
    private lazy var director = MidgarOfferRibbonDirector(stage: MidgarOfferRibbonDirector.Stage(
        isClear: { [weak self] in self?.isClear ?? false },
        prepare: { [weak self] offer in
            guard let width = self?.width else { return }
            self?.prepared = await MidgarOfferRibbonView.prepared(for: offer, theme: .current, width: width)
        },
        present: { [weak self] offer, end in self?.present(offer, end) },
        withdraw: { [weak self] in self?.ribbon?.leave(.withdrawn) },
        openPlans: { [weak self] offer in self?.openPlans(offer) }
    ))

    /// Adds the ribbon to a screen.
    ///
    /// - Parameters:
    ///   - screen: The app's first screen, whose view is loaded.
    ///   - header: A bar of the app's own at the top of the screen, which the ribbon then lands under. Without one it lands under the navigation bar.
    ///   - isGoodMoment: Whether nothing the person does right now should be spoken over, such as a game or a stream. Asked again until it is.
    ///   - makeRoom: For a screen that lays itself out, such as a SwiftUI one: how tall an empty row to keep at the head of its content, zero when none, and whether the change slides into view. A UIKit screen leaves it out, and its scroll view is moved for it.
    ///   - openPlans: Opens the app's paywall, which shows the same offer. The store opens it with this too.
    @discardableResult
    public static func attach(
        to screen: UIViewController, below header: UIView? = nil, isGoodMoment: @escaping @MainActor () -> Bool = { true },
        makeRoom: (@MainActor (CGFloat, Bool) -> Void)? = nil, openPlans: @escaping @MainActor (MidgarOffer) -> Void
    ) -> MidgarOfferRibbon {
        let ribbon = MidgarOfferRibbon(screen: screen, header: header, isGoodMoment: isGoodMoment, makeRoom: makeRoom, openPlans: openPlans)
        MidgarOffers.openPlans = openPlans
        screen.addChild(ribbon)
        screen.view.addSubview(ribbon.view)
        ribbon.settle(in: screen.view)
        ribbon.didMove(toParent: screen)
        return ribbon
    }

    private init(screen: UIViewController, header: UIView?, isGoodMoment: @escaping @MainActor () -> Bool, makeRoom: (@MainActor (CGFloat, Bool) -> Void)?, openPlans: @escaping @MainActor (MidgarOffer) -> Void) {
        self.screen = screen
        self.header = header
        self.isGoodMoment = isGoodMoment
        self.makeRoom = makeRoom
        self.openPlans = openPlans
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override public func loadView() {
        let view = MidgarOfferRibbonPlace()
        view.backgroundColor = .clear
        view.layer.zPosition = 1
        self.view = view
    }

    /// The place is as wide as the screen and as tall as the ribbon in it. In a screen that is itself a scroll view it stays with the frame and not with what scrolls.
    private func settle(in parent: UIView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        let frame = (parent as? UIScrollView)?.frameLayoutGuide
        let height = view.heightAnchor.constraint(equalToConstant: 0)
        height.priority = .fittingSizeLevel
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: header?.bottomAnchor ?? parent.safeAreaLayoutGuide.topAnchor, constant: Self.gap),
            view.leadingAnchor.constraint(equalTo: frame?.leadingAnchor ?? parent.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: frame?.trailingAnchor ?? parent.trailingAnchor),
            height
        ])
    }

    override public func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        director.appeared()
    }

    override public func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        director.left()
    }

    override public func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard ribbon != nil else {
            return
        }
        room?.fit(view)
        followContent()
    }

    // MARK: Showing

    /// How wide the ribbon stands on this screen.
    private var width: CGFloat {
        min(Self.widest, view.safeAreaLayoutGuide.layoutFrame.width - 2 * Self.margin)
    }

    private func present(_ offer: MidgarOffer, _ onEnd: @escaping @MainActor (MidgarBanner.End) -> Void) {
        let ribbon = prepared.flatMap { $0.offer == offer ? $0 : nil } ?? MidgarOfferRibbonView(offer: offer, theme: .current)
        prepared = nil
        ribbon.onEnd = { [weak self] end in
            self?.makeWayAgain()
            onEnd(end)
        }
        view.transform = .identity
        ribbon.translatesAutoresizingMaskIntoConstraints = false
        view.superview?.bringSubviewToFront(view)
        view.addSubview(ribbon)
        let width = ribbon.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor, constant: -2 * Self.margin)
        width.priority = .defaultHigh
        NSLayoutConstraint.activate([
            ribbon.topAnchor.constraint(equalTo: view.topAnchor),
            ribbon.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            ribbon.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            ribbon.widthAnchor.constraint(lessThanOrEqualToConstant: Self.widest),
            width
        ])
        self.ribbon = ribbon
        ribbon.fit(width: self.width)
        view.superview?.layoutIfNeeded()
        ribbon.wait()
        Task { [weak self] in
            try? await Task.sleep(for: MidgarOfferRibbonView.breath)
            self?.land(ribbon)
        }
    }

    /// Lands the ribbon a frame after it was laid out and its words were drawn. It may have been called back in between.
    private func land(_ ribbon: MidgarOfferRibbonView) {
        guard !ribbon.isLeaving else {
            return
        }
        room = scroller.flatMap(roomOn)
        ribbon.land { [room] in room?.open() }
        foldWithScrolling()
    }

    private func roomOn(_ scroller: UIScrollView) -> (any MidgarOfferRibbonMakingRoom)? {
        guard let makeRoom else {
            return MidgarOfferRibbonRoom(in: scroller, for: view)
        }
        return MidgarOfferRibbonRow(in: scroller, for: view, give: makeRoom)
    }

    private func foldWithScrolling() {
        guard let scroller else {
            return
        }
        let start = scroller.contentOffset.y
        scrolling = scroller.observe(\.contentOffset, options: [.new]) { [weak self] _, change in
            let offset = change.newValue?.y ?? start
            MainActor.assumeIsolated {
                self?.followContent()
                if offset - start > Self.fold {
                    self?.ribbon?.leave(.faded)
                }
            }
        }
    }

    /// Keeps the ribbon at the head of the content that made room for it.
    private func followContent() {
        guard scrolling != nil, let room else {
            return
        }
        view.transform = CGAffineTransform(translationX: 0, y: room.drift(of: view))
    }

    private func makeWayAgain() {
        scrolling = nil
        room?.close()
        room = nil
    }

    // MARK: The moment

    /// Whether the ribbon would land on this screen and nothing else: the app is in front, no other window of its own has taken over, the screen is at rest, and what a finger would meet there belongs to the screen.
    private var isClear: Bool {
        guard let screen, let window = view.window, let scene = window.windowScene, scene.activationState == .foregroundActive, scene.keyWindow === window,
              screen.presentedViewController == nil, screen.transitionCoordinator == nil, !MidgarBannerPresenter.isShowing,
              scroller.map({ !$0.isTracking && !$0.isDecelerating && $0.refreshControl?.isRefreshing != true }) ?? true, isGoodMoment()
        else {
            return false
        }
        let spot = view.convert(CGPoint(x: view.bounds.midX, y: 28), to: window)
        guard window.bounds.contains(spot), let met = window.hitTest(spot, with: nil) else {
            return false
        }
        return met.isDescendant(of: screen.view)
    }

    private var scroller: UIScrollView? {
        screen.flatMap { $0.contentScrollView(for: .top) ?? Self.scrollView(in: $0.viewIfLoaded, depth: 4) }
    }

    private static func scrollView(in view: UIView?, depth: Int) -> UIScrollView? {
        guard let view, depth > 0 else {
            return nil
        }
        if let scroller = view as? UIScrollView, scroller.bounds.height > scroller.bounds.width / 2 {
            return scroller
        }
        return view.subviews.lazy.compactMap { scrollView(in: $0, depth: depth - 1) }.first
    }
}

/// Lets every touch beside the ribbon through to the screen.
private final class MidgarOfferRibbonPlace: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}
#endif
