#if os(iOS) || os(visionOS)
import MidgarBoard
import UIKit

/// The small pictures over the words, each with a button that takes it out again.
final class BoardPictureStrip: BoardScroll {
    var onOpen: ((MidgarBoardPicture) -> Void)?
    var onRemove: ((MidgarBoardPicture) -> Void)?
    var thumbnail: ((MidgarBoardPicture) async -> UIImage?)?
    /// Whether it takes no more width than its pictures, as beside the words, or all there is, as over them.
    var isAsWideAsItsPictures = false {
        didSet { snug.isActive = isAsWideAsItsPictures }
    }
    private let row = UIStackView.board(.horizontal, spacing: 8)
    private lazy var snug = frameLayoutGuide.widthAnchor.constraint(equalTo: contentLayoutGuide.widthAnchor)
    private var tiles: [BoardPictureTile] = []
    private var spinners: [UIView] = []
    private var showsNewest = false

    init() {
        super.init(frame: .zero)
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        snug.priority = .defaultHigh
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 4, trailing: 8)
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        let hug = row.trailingAnchor.constraint(equalTo: contentLayoutGuide.trailingAnchor)
        hug.priority = .defaultHigh - 1
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: contentLayoutGuide.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: contentLayoutGuide.leadingAnchor),
            row.trailingAnchor.constraint(lessThanOrEqualTo: contentLayoutGuide.trailingAnchor),
            hug,
            contentLayoutGuide.widthAnchor.constraint(greaterThanOrEqualTo: frameLayoutGuide.widthAnchor),
            row.heightAnchor.constraint(equalTo: frameLayoutGuide.heightAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Shows these pictures, and a spinner for each one that is still being read. A picture that was there keeps its tile, so it does not blink.
    func show(_ pictures: [MidgarBoardPicture], arriving: Int) {
        guard pictures != tiles.map(\.picture) || arriving != spinners.count else {
            return
        }
        showsNewest = pictures.count + arriving > tiles.count + spinners.count
        tiles = pictures.map { picture in tiles.first { $0.picture == picture } ?? makeTile(picture) }
        for (index, tile) in tiles.enumerated() {
            tile.name = BoardStrings.picture(index + 1, of: tiles.count)
        }
        spinners = (0..<arriving).map { $0 < spinners.count ? spinners[$0] : makeSpinner() }
        row.hold(tiles + spinners)
        setNeedsLayout()
    }

    /// The button that takes out the picture at a place, or the last one when there are fewer; nil when there is none.
    func remover(near place: Int) -> UIView? {
        tiles.isEmpty ? nil : tiles[min(place, tiles.count - 1)].remover
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if showsNewest, bounds.width > 0, contentSize.width > 0 {
            showsNewest = false
            scrollToNewest()
        }
    }

    /// Goes to the picture that was added last, at the end the row runs to.
    private func scrollToNewest() {
        let end = max(0, contentSize.width - bounds.width)
        contentOffset.x = effectiveUserInterfaceLayoutDirection == .rightToLeft ? 0 : end
    }

    private func makeTile(_ picture: MidgarBoardPicture) -> BoardPictureTile {
        let tile = BoardPictureTile(picture, onOpen: { [weak self] in self?.onOpen?(picture) }, onRemove: { [weak self] in self?.onRemove?(picture) })
        Task { [weak self, weak tile] in
            tile?.image = await self?.thumbnail?(picture)
        }
        return tile
    }

    private func makeSpinner() -> UIView {
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.startAnimating()
        spinner.backgroundColor = .secondarySystemFill
        spinner.layer.cornerRadius = 12
        spinner.layer.cornerCurve = .continuous
        spinner.widthAnchor.constraint(equalToConstant: 64).isActive = true
        spinner.heightAnchor.constraint(equalToConstant: 84).isActive = true
        return spinner
    }
}

/// One picture that goes along: it opens to draw on, and a button in its corner takes it out again.
final class BoardPictureTile: UIView {
    private static let overhang: CGFloat = 7

    let picture: MidgarBoardPicture
    let remover: UIButton
    private let opener = UIButton(type: .custom)

    init(_ picture: MidgarBoardPicture, onOpen: @escaping @MainActor () -> Void, onRemove: @escaping @MainActor () -> Void) {
        self.picture = picture
        remover = Self.makeRemover(onRemove)
        super.init(frame: .zero)
        opener.backgroundColor = .secondarySystemFill
        opener.layer.cornerRadius = 12
        opener.layer.cornerCurve = .continuous
        opener.clipsToBounds = true
        opener.imageView?.contentMode = .scaleAspectFill
        opener.accessibilityHint = BoardStrings.markUpPicture
        opener.accessibilityIgnoresInvertColors = true
        opener.addAction(UIAction { _ in onOpen() }, for: .primaryActionTriggered)
        let ratio = CGFloat(picture.width) / CGFloat(max(1, picture.height))
        opener.heightAnchor.constraint(equalToConstant: 84).isActive = true
        opener.widthAnchor.constraint(equalToConstant: min(150, max(48, 84 * ratio))).isActive = true
        fill(with: opener)
        remover.translatesAutoresizingMaskIntoConstraints = false
        addSubview(remover)
        NSLayoutConstraint.activate([
            remover.topAnchor.constraint(equalTo: topAnchor, constant: -Self.overhang),
            remover.trailingAnchor.constraint(equalTo: trailingAnchor, constant: Self.overhang),
            remover.widthAnchor.constraint(equalToConstant: 44),
            remover.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The corner button reaches past the picture, so that more of a small picture is left to open it with.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        super.point(inside: point, with: event) || remover.frame.contains(point)
    }

    var image: UIImage? {
        get { opener.image(for: .normal) }
        set { BoardMotion.exchange(in: opener) { opener.setImage(newValue, for: .normal) } }
    }

    /// What it is called, which changes with its place among the others.
    var name: String? {
        get { opener.accessibilityLabel }
        set {
            opener.accessibilityLabel = newValue
            remover.accessibilityLabel = [BoardStrings.removePicture, newValue].compactMap { $0 }.joined(separator: ", ")
        }
    }

    private static func makeRemover(_ act: @escaping @MainActor () -> Void) -> UIButton {
        var look = UIButton.Configuration.filled()
        look.image = UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .bold))
        look.baseBackgroundColor = UIColor.black.withAlphaComponent(0.6)
        look.baseForegroundColor = .white
        look.cornerStyle = .capsule
        look.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)
        look.background.backgroundInsets = look.contentInsets
        let button = UIButton(configuration: look, primaryAction: UIAction { _ in act() })
        button.accessibilityUserInputLabels = [BoardStrings.removePicture]
        return button
    }
}
#endif
