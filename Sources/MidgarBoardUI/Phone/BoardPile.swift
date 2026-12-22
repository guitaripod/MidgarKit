#if os(iOS) || os(visionOS)
import UIKit

/// Rows under one another, each as tall as its own words make it. In a stack view every row hangs on the page's width and on all the rows above it, and the layout engine weighs them all again for each new one. Here a row's width and place are numbers that are counted for it. An older row that joins above gets a place above zero, and the pile looks at its rows from there, as a scroll view does, so none of the others move. One more row then costs the same in a conversation of two hundred as in one of two.
final class BoardPile: UIView {
    typealias Row = (view: UIView, gap: CGFloat)

    private struct Place {
        let view: UIView
        let top: NSLayoutConstraint
        let width: NSLayoutConstraint
        /// How far the row is from the one above it.
        var gap: CGFloat
    }

    private var places: [Place] = []
    /// The row the others are counted from, up and down. It keeps its place for as long as it is there.
    private weak var mark: UIView?
    private lazy var height = heightAnchor.constraint(equalToConstant: 0)
    /// Runs each time the rows found their places.
    var onLayout: (() -> Void)?

    init() {
        super.init(frame: .zero)
        height.isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Shows these rows from top to bottom, each at its distance from the one above it. Those that were there stay the same views.
    func show(_ rows: [Row]) {
        let staying = Set(rows.map { ObjectIdentifier($0.view) })
        for place in places where !staying.contains(ObjectIdentifier(place.view)) {
            place.view.removeFromSuperview()
        }
        let before = Dictionary(uniqueKeysWithValues: places.map { (ObjectIdentifier($0.view), $0) })
        places = rows.enumerated().map { index, row in
            if index >= subviews.count || subviews[index] !== row.view {
                insertSubview(row.view, at: index)
            }
            var place = before[ObjectIdentifier(row.view)] ?? hold(row)
            place.gap = row.gap
            return place
        }
        setNeedsLayout()
    }

    /// Puts one more row above all others.
    func lead(with row: Row) {
        insertSubview(row.view, at: 0)
        places.insert(hold(row), at: 0)
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0 else {
            return
        }
        let first = places.firstIndex { $0.view === mark } ?? 0
        mark = places.isEmpty ? nil : places[first].view
        var start = places.isEmpty ? 0 : places[first].top.constant
        var end = start
        for (index, place) in places.enumerated().dropFirst(first) {
            end += index == first ? 0 : place.gap
            put(place, at: end)
            end += place.view.bounds.height
        }
        for index in (0..<first).reversed() {
            start -= places[index].view.bounds.height + places[index + 1].gap
            put(places[index], at: start)
        }
        height.set(end - start)
        if bounds.origin.y != start {
            bounds.origin.y = start
        }
        onLayout?()
    }

    private func hold(_ row: Row) -> Place {
        row.view.translatesAutoresizingMaskIntoConstraints = false
        let place = Place(view: row.view, top: row.view.topAnchor.constraint(equalTo: topAnchor), width: row.view.widthAnchor.constraint(equalToConstant: bounds.width), gap: row.gap)
        NSLayoutConstraint.activate([row.view.leadingAnchor.constraint(equalTo: leadingAnchor), place.top])
        place.width.isActive = bounds.width > 0
        return place
    }

    private func put(_ place: Place, at y: CGFloat) {
        place.top.set(y)
        place.width.set(bounds.width)
        if !place.width.isActive {
            place.width.isActive = true
        }
    }
}

/// A scroll view that also follows a finger that rested on a button or a row before it moved, which UIKit's own does not. It tells each time it was laid out, which is when it knows how long the page became.
class BoardScroll: UIScrollView {
    var onLayout: (() -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout?()
    }

    override func touchesShouldCancel(in view: UIView) -> Bool {
        true
    }
}

private extension NSLayoutConstraint {
    /// Changes the constant only when it is another one, since even the same one makes the layout engine work.
    func set(_ new: CGFloat) {
        if constant != new {
            constant = new
        }
    }
}
#endif
