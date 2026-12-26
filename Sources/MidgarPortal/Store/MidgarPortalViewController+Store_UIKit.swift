#if os(iOS)
import MidgarCore
import MidgarOffers
import UIKit

/// The way between the portal's two rooms: the honeycomb comes toward the reader and dissolves, and the store rises out of it. Going back runs the same way in reverse.
extension MidgarPortalViewController {
    private static let depth: CGFloat = 1.22
    private static let rise: CGFloat = 44

    func syncStore(isMoving: Bool) {
        header.isInStore = model.isInStore
        room?.show(model.storeRoom)
        guard model.isInStore != (room != nil) else { return }
        if model.isInStore {
            enter(isMoving: isMoving)
        } else {
            leave(isMoving: isMoving)
        }
    }

    func place(_ room: StoreRoomView, under header: CGRect) {
        room.bounds.size = CGSize(width: view.bounds.width, height: max(0, view.bounds.height - header.maxY))
        room.center = CGPoint(x: view.bounds.midX, y: header.maxY + room.bounds.height / 2)
    }

    private func enter(isMoving: Bool) {
        let next = StoreRoomView()
        next.onWish = { [weak self] in self?.grant($0) }
        next.onSeen = { [weak self] in self?.model.recordSeen($0) }
        next.alpha = 0
        view.insertSubview(next, belowSubview: header)
        room = next
        view.setNeedsLayout()
        view.layoutIfNeeded()
        next.show(model.storeRoom)
        next.layoutIfNeeded()
        next.transform = isMoving ? CGAffineTransform(translationX: 0, y: Self.rise) : .identity
        canvas.isUserInteractionEnabled = false
        canvas.accessibilityElementsHidden = true
        card.accessibilityElementsHidden = true
        move(isMoving) { [self] in
            next.alpha = 1
            next.transform = .identity
            canvas.alpha = 0
            canvas.transform = isMoving ? CGAffineTransform(scaleX: Self.depth, y: Self.depth) : .identity
            card.alpha = 0
            card.transform = isMoving ? CGAffineTransform(translationX: 0, y: Self.rise) : .identity
        } completion: { [weak self] in
            guard let self, room === next else { return }
            canvas.isResting = true
        }
        UIAccessibility.post(notification: .screenChanged, argument: header)
    }

    private func leave(isMoving: Bool) {
        guard let old = room else { return }
        room = nil
        old.isUserInteractionEnabled = false
        canvas.isResting = false
        canvas.isUserInteractionEnabled = true
        canvas.accessibilityElementsHidden = false
        card.accessibilityElementsHidden = false
        move(isMoving) { [self] in
            old.alpha = 0
            old.transform = isMoving ? CGAffineTransform(translationX: 0, y: Self.rise) : .identity
            for view in [canvas, card] as [UIView] {
                view.alpha = 1
                view.transform = .identity
            }
        } completion: {
            old.removeFromSuperview()
        }
        UIAccessibility.post(notification: .screenChanged, argument: header)
    }

    private func move(_ isMoving: Bool, _ change: @escaping () -> Void, completion: (() -> Void)? = nil) {
        guard isMoving else {
            UIView.animate(withDuration: view.window == nil ? 0 : 0.2, animations: change) { _ in completion?() }
            return
        }
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.92, initialSpringVelocity: 0, options: [.beginFromCurrentState, .allowUserInteraction], animations: change) { _ in completion?() }
    }

    private func grant(_ wish: StoreRoomWish) {
        switch wish {
        case .app(let app):
            model.perform(model.action(for: app))
        case .gifts(let offer):
            offer.map { MidgarOffers.shared?.didOpen($0, at: .store) }
            if #available(iOS 17.0, *) { MidgarPassDoor.presentGifts(offer, from: self) }
        case .passes:
            if #available(iOS 17.0, *) { MidgarPassDoor.present(from: self) }
        case .nextPass:
            if #available(iOS 17.0, *) { MidgarPassDoor.presentNextStep(from: self) }
        case .offer(let offer):
            model.open(offer) { [weak self] in self?.showPlans(for: $0) }
        }
    }

    /// The offer is sold on the app's own paywall, which lies under the portal.
    private func showPlans(for offer: MidgarOffer) {
        guard let openPlans = MidgarOffers.openPlans else { return }
        close(then: { openPlans(offer) })
    }
}
#endif
