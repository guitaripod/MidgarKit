#if os(iOS)
import MidgarMedia
import MidgarUI
import UIKit

/// What a stage says and offers while it has no finished picture to show. The kit has one of its own; an app that offers
/// more than words and buttons there brings another.
@MainActor
public protocol MediaStageFurniture: UIView {
    /// Takes in what is said and offered now, and hides itself where that is nothing.
    func apply(_ state: MediaStageState, look: MediaStageLook)
    /// Stands everything in `clear` and says what is left of it for the opening, which is nothing where the words need all
    /// of it: it then steps back behind them. `frame` is the rectangle the picture will be made in.
    func place(in clear: CGRect, frame: CGRect) -> CGRect
    /// Takes in the size somebody reads at.
    func restyle()
}

/// A line or two in the mouth of the opening, and under it what can be done.
public final class MediaStageColumn: UIView, MediaStageFurniture {
    public var onRemedy: ((Int) -> Void)?

    private enum Stand {
        case mouth
        case frame
        case foot
        case over
    }

    private let title = UILabel()
    private let line = UILabel()
    private let remedies = UIStackView()
    private var stand = Stand.mouth
    private var offered: [String] = []

    private static let gap: CGFloat = 12
    private static let widest: CGFloat = 440
    /// How much of a circle's width and height words may take and still have it closed round them.
    private static let mouth = CGSize(width: 1.46, height: 1.24)
    private static let framed: CGFloat = 0.66
    private static let leastOpening: CGFloat = 120

    public init() {
        super.init(frame: .zero)
        for label in [title, line] {
            label.numberOfLines = 0
            label.textAlignment = .center
            addSubview(label)
        }
        title.accessibilityTraits = .header
        remedies.axis = .vertical
        remedies.alignment = .center
        remedies.spacing = 8
        addSubview(remedies)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not available") }

    public func apply(_ state: MediaStageState, look: MediaStageLook) {
        let hasFailed = state.face == .failed
        isHidden = !(state.face == .empty || hasFailed || state.face == .stopped && state.picture == nil)
        guard !isHidden else { return }
        stand = state.face == .empty ? (state.isFramed ? .frame : .mouth) : (state.picture == nil ? .foot : .over)
        title.attributedText = MediaStageLook.written(
            state.face == .empty ? state.emptyTitle : state.sentence, in: look.strong(),
            color: hasFailed && stand != .over ? look.danger : look.label)
        line.attributedText = MediaStageLook.written(
            state.face == .empty ? state.emptyBody : state.note ?? state.caption, in: look.detail(),
            color: stand == .over ? look.label : look.quiet)
        line.numberOfLines = state.face == .empty ? 0 : 3
        line.lineBreakMode = .byTruncatingTail
        offer(state.remedies, look: look)
        setNeedsLayout()
    }

    public func restyle() { offered = [] }

    private func offer(_ words: [String], look: MediaStageLook) {
        guard words != offered else { return }
        offered = words
        remedies.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, words) in words.enumerated() {
            let button = UIButton(configuration: Self.face(isFirst: index == 0, look: look))
            button.configuration?.attributedTitle = AttributedString(words, attributes: AttributeContainer([.font: look.strong()]))
            button.addAction(UIAction { [weak self] _ in self?.onRemedy?(index) }, for: .touchUpInside)
            button.midgarLiftsOnHover()
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            remedies.addArrangedSubview(button)
        }
    }

    private static func face(isFirst: Bool, look: MediaStageLook) -> UIButton.Configuration {
        var face: UIButton.Configuration
        if #available(iOS 26, *) {
            face = isFirst ? .prominentGlass() : .glass()
        } else {
            face = isFirst ? .filled() : .gray()
        }
        face.cornerStyle = .capsule
        if isFirst { face.baseBackgroundColor = look.accent } else { face.baseForegroundColor = look.label }
        face.contentInsets = NSDirectionalEdgeInsets(top: 11, leading: 22, bottom: 11, trailing: 22)
        return face
    }

    /// The sentence and what can be done never go. The explaining line does where there is no room for it.
    public func place(in clear: CGRect, frame: CGRect) -> CGRect {
        title.isHidden = (title.text ?? "").isEmpty
        line.isHidden = (line.text ?? "").isEmpty
        remedies.isHidden = offered.isEmpty
        switch stand {
        case .mouth: return speakFromInside(clear)
        case .frame:
            let width = max(0, frame.width - 32)
            if textHeight(within: width) > frame.height * Self.framed { line.isHidden = true }
            centre(in: frame, width: width)
            return clear
        case .foot: return standUnder(clear)
        case .over:
            standAll(in: clear)
            return clear
        }
    }

    private func speakFromInside(_ clear: CGRect) -> CGRect {
        let reach = CGFloat(MediaPortalDirector.radius(in: MediaRect(clear)))
        let width = reach * Self.mouth.width
        if textHeight(within: width) > reach * Self.mouth.height { line.isHidden = true }
        guard textHeight(within: width) > reach * 1.7 else {
            centre(in: clear, width: width)
            return clear
        }
        line.isHidden = (line.text ?? "").isEmpty
        return standUnder(clear)
    }

    private func standUnder(_ clear: CGRect) -> CGRect {
        let width = Self.width(in: clear)
        if wholeHeight(within: width) > clear.height { line.isHidden = true }
        let height = wholeHeight(within: width)
        let left = clear.height - height - 2 * Self.gap
        guard left >= Self.leastOpening else {
            standAll(in: clear)
            return .zero
        }
        lay(in: CGRect(x: clear.midX - width / 2, y: clear.maxY - height - Self.gap, width: width, height: height))
        return CGRect(x: clear.minX, y: clear.minY, width: clear.width, height: left)
    }

    private func standAll(in clear: CGRect) {
        let width = Self.width(in: clear)
        if wholeHeight(within: width) > clear.height { line.isHidden = true }
        let height = wholeHeight(within: width)
        lay(in: CGRect(x: clear.midX - width / 2, y: clear.midY - height / 2, width: width, height: height))
    }

    private static func width(in clear: CGRect) -> CGFloat { max(0, min(clear.width - 48, widest)) }

    private func lay(in room: CGRect) {
        let words = textHeight(within: room.width)
        centre(in: CGRect(x: room.minX, y: room.minY, width: room.width, height: words), width: room.width)
        guard !remedies.isHidden else { return }
        let size = offerSize(within: room.width)
        remedies.frame = CGRect(x: room.midX - size.width / 2, y: room.minY + words + Self.gap, width: size.width, height: size.height)
    }

    private func offerSize(within width: CGFloat) -> CGSize {
        let natural = remedies.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        guard natural.width > width else { return natural }
        return remedies.systemLayoutSizeFitting(
            CGSize(width: width, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
    }

    private func wholeHeight(within width: CGFloat) -> CGFloat {
        textHeight(within: width) + (remedies.isHidden ? 0 : offerSize(within: width).height + Self.gap)
    }

    private func textHeight(within width: CGFloat) -> CGFloat {
        let room = CGSize(width: max(width, 1), height: .greatestFiniteMagnitude)
        let parts = [title, line].filter { !$0.isHidden }.map { ceil($0.sizeThatFits(room).height) }
        return parts.reduce(0, +) + CGFloat(max(parts.count - 1, 0)) * 4
    }

    private func centre(in room: CGRect, width: CGFloat) {
        var top = room.midY - textHeight(within: width) / 2
        for label in [title, line] where !label.isHidden {
            let height = ceil(label.sizeThatFits(CGSize(width: max(width, 1), height: .greatestFiniteMagnitude)).height)
            label.stand(in: CGRect(x: room.midX - width / 2, y: top, width: width, height: height))
            top += height + 4
        }
    }
}
#endif
