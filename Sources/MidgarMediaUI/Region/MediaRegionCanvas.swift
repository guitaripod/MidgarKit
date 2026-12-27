#if os(iOS)
import MidgarMedia
import MidgarUI
import UIKit

/// The picture's own rectangle, which a finger paints on. What is painted is seen through, so the picture stays readable
/// under it.
final class MediaRegionCanvas: UIView {
    /// Something was painted or taken back.
    var onChange: (() -> Void)?
    /// How thick a stroke is, in shares of the picture's longer side as it is seen: closer up, the same finger is finer.
    var thickness: CGFloat = 0.09
    var erases = false
    /// How much closer the picture is than when it fits.
    var zoom: CGFloat = 1
    var ink: UIColor = .systemPurple { didSet { setNeedsDisplay() } }
    private(set) var region = MediaRegion()

    private let paper: MediaRegionPaper
    private var live: MediaRegion.Stroke?
    private var cells: [MediaRegionCell] = []

    /// The longest side of the paper that is looked at. The one that is sent is drawn at its own size.
    private static let side: CGFloat = 1024

    init?(ratio: CGFloat) {
        let size = ratio > 1 ? CGSize(width: Self.side / ratio, height: Self.side) : CGSize(width: Self.side, height: Self.side * ratio)
        guard let paper = MediaRegionPaper(width: Int(size.width.rounded()), height: Int(size.height.rounded())) else { return nil }
        self.paper = paper
        super.init(frame: .zero)
        isOpaque = false
        contentMode = .redraw
        isMultipleTouchEnabled = false
        cells = (0..<9).map { MediaRegionCell(index: $0, canvas: self) }
        accessibilityElements = cells
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not available") }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), let image = paper.image() else { return }
        context.clip(to: rect)
        context.translateBy(x: 0, y: bounds.height)
        context.scaleBy(x: 1, y: -1)
        context.clip(to: bounds, mask: image)
        for light in [UIColor.white.withAlphaComponent(0.4), ink.withAlphaComponent(0.6)] {
            context.setFillColor(light.cgColor)
            context.fill(bounds)
        }
    }

    private func share(_ point: CGPoint) -> MediaPoint {
        MediaPoint(x: Double(point.x / max(bounds.width, 1)), y: Double(point.y / max(bounds.height, 1)))
    }

    func begin(at point: CGPoint) {
        live = MediaRegion.Stroke(points: [share(point)], width: Double(thickness / max(zoom, 0.1)), erases: erases)
        extend(from: 0)
    }

    func move(to points: [CGPoint]) {
        guard let last = live?.points.count, !points.isEmpty else { return }
        live?.points += points.map(share)
        extend(from: last - 1)
    }

    /// Keeps the stroke, or drops it where it turned out to be the first of two fingers.
    func end(isKept: Bool) {
        guard let stroke = live else { return }
        live = nil
        if isKept { return add(.stroke(stroke), isDrawn: true) }
        redraw()
    }

    private func extend(from first: Int) {
        guard let live else { return }
        let touched = paper.draw(live, from: first)
        setNeedsDisplay(
            CGRect(
                x: touched.minX * bounds.width, y: touched.minY * bounds.height, width: touched.width * bounds.width,
                height: touched.height * bounds.height))
    }

    func add(_ mark: MediaRegion.Mark, isDrawn: Bool = false) {
        region.add(mark)
        if !isDrawn {
            paper.draw(mark)
            setNeedsDisplay()
        }
        onChange?()
    }

    func undo() {
        guard region.undo() else { return }
        redraw()
        onChange?()
    }

    private func redraw() {
        paper.draw(region)
        setNeedsDisplay()
    }

    var hasPaint: Bool { !region.isEmpty && paper.hasPaint }

    override func layoutSubviews() {
        super.layoutSubviews()
        for cell in cells {
            let share = MediaRegion.cell(cell.index)
            cell.accessibilityFrameInContainerSpace = CGRect(
                x: share.x * bounds.width, y: share.y * bounds.height, width: share.width * bounds.width,
                height: share.height * bounds.height)
        }
    }
}

/// A ninth of the picture that VoiceOver, Switch Control and Voice Control turn on and off, for whom there is no
/// painting with a finger.
private final class MediaRegionCell: UIAccessibilityElement {
    let index: Int
    private weak var canvas: MediaRegionCanvas?

    init(index: Int, canvas: MediaRegionCanvas) {
        self.index = index
        self.canvas = canvas
        super.init(accessibilityContainer: canvas)
        accessibilityLabel = MediaWords.cell(index)
        accessibilityHint = MediaWords.cellHint
    }

    override var accessibilityTraits: UIAccessibilityTraits {
        get { canvas?.region.hasCell(index) == true ? [.button, .selected] : .button }
        set {}
    }

    override func accessibilityActivate() -> Bool {
        guard let canvas else { return false }
        canvas.add(.cell(index, isOn: !canvas.region.hasCell(index)))
        MidgarHaptics.shared.selection()
        return true
    }
}
#endif
