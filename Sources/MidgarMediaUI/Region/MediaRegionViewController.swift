#if os(iOS)
import MidgarCore
import MidgarMedia
import MidgarUI
import UIKit

/// Painting over the part of a picture that may change. One finger paints, two move and come closer, and what is sent is
/// drawn again at the picture's own size, so a stroke made on a small screen is not a coarse one.
public final class MediaRegionViewController: UIViewController {
    /// The region that was painted, once somebody is done with it.
    public var onDone: ((MediaRegion) -> Void)?

    private let picture: UIImage
    private let look: MediaStageLook
    private let canvas: MediaRegionCanvas
    private let page = UIView()
    private let paper = UIImageView()
    private let scroll = UIScrollView()
    private let bar = MidgarGlass.effectView(fallback: .systemThinMaterial)
    private let tools = UISegmentedControl()
    private let size = UISlider()
    private let undoButton = UIButton(type: .system)
    private let hint = UILabel()
    private lazy var painter = MediaPaintGesture(target: self, action: #selector(painted))
    private lazy var doneItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in self?.finish() })
    private var fitted = CGSize.zero

    private static let thinnest: Float = 0.02, thickest: Float = 0.2

    /// Nil for a picture with no size.
    public init?(picture: UIImage, look: MediaStageLook) {
        guard picture.size.width > 0, let canvas = MediaRegionCanvas(ratio: picture.size.height / picture.size.width) else { return nil }
        self.picture = picture
        self.look = look
        self.canvas = canvas
        super.init(nibName: nil, bundle: nil)
        title = MediaWords.regionTitle
        isModalInPresentation = true
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not available") }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = look.ground
        view.tintColor = look.accent
        navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in self?.leave() })
        doneItem.tintColor = look.accent
        navigationItem.rightBarButtonItem = doneItem
        paper.image = picture
        paper.isAccessibilityElement = false
        canvas.ink = look.accent
        canvas.onChange = { [weak self] in self?.changed() }
        page.addSubview(paper)
        page.addSubview(canvas)
        canvas.addGestureRecognizer(painter)
        scroll.delegate = self
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.showsVerticalScrollIndicator = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.panGestureRecognizer.minimumNumberOfTouches = 2
        scroll.addSubview(page)
        view.addSubview(scroll)
        furnish()
        changed()
    }

    private func furnish() {
        tools.insertSegment(action: tool("paintbrush.pointed.fill", MediaWords.paint, erases: false), at: 0, animated: false)
        tools.insertSegment(action: tool("eraser.fill", MediaWords.erase, erases: true), at: 1, animated: false)
        tools.selectedSegmentIndex = 0
        size.minimumValue = Self.thinnest
        size.maximumValue = Self.thickest
        size.value = Float(canvas.thickness)
        size.accessibilityLabel = MediaWords.brushSize
        size.addAction(UIAction { [weak self] _ in self?.canvas.thickness = CGFloat(self?.size.value ?? 0.09) }, for: .valueChanged)
        undoButton.setImage(UIImage(systemName: "arrow.uturn.backward"), for: .normal)
        undoButton.accessibilityLabel = MediaWords.undo
        undoButton.addAction(UIAction { [weak self] _ in self?.takeBack() }, for: .primaryActionTriggered)
        for part in [tools, undoButton] as [UIView] {
            part.setContentHuggingPriority(.required, for: .horizontal)
            part.showsLargeContentViewer = true
        }
        let row = UIStackView(arrangedSubviews: [tools, size, undoButton])
        row.spacing = 16
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.clipsToBounds = true
        bar.layer.cornerRadius = 28
        bar.layer.cornerCurve = .continuous
        bar.contentView.addSubview(row)
        hint.text = MediaWords.regionHint
        hint.font = look.detail()
        hint.adjustsFontForContentSizeCategory = true
        hint.textColor = look.secondaryLabel
        hint.textAlignment = .center
        hint.numberOfLines = 0
        hint.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hint)
        view.addSubview(bar)
        let safe = view.safeAreaLayoutGuide
        let wide = bar.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -32)
        wide.priority = .defaultHigh
        NSLayoutConstraint.activate([
            wide,
            bar.widthAnchor.constraint(lessThanOrEqualToConstant: 460),
            bar.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            bar.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -8),
            bar.heightAnchor.constraint(greaterThanOrEqualToConstant: 56),
            row.leadingAnchor.constraint(equalTo: bar.contentView.leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: bar.contentView.trailingAnchor, constant: -8),
            row.topAnchor.constraint(equalTo: bar.contentView.topAnchor, constant: 6),
            row.bottomAnchor.constraint(equalTo: bar.contentView.bottomAnchor, constant: -6),
            tools.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            tools.widthAnchor.constraint(greaterThanOrEqualToConstant: 112),
            undoButton.widthAnchor.constraint(equalToConstant: 48),
            undoButton.heightAnchor.constraint(equalToConstant: 44),
            hint.topAnchor.constraint(equalTo: safe.topAnchor, constant: 8),
            hint.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            hint.widthAnchor.constraint(lessThanOrEqualTo: safe.widthAnchor, constant: -48),
        ])
    }

    private func tool(_ symbol: String, _ name: String, erases: Bool) -> UIAction {
        let image = UIImage(systemName: symbol)
        image?.accessibilityLabel = name
        return UIAction(image: image) { [weak self] _ in
            self?.canvas.erases = erases
            MidgarHaptics.shared.selection()
        }
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        scroll.frame = view.bounds
        let top = hint.frame.maxY + 12, foot = bar.frame.minY - 16
        let room = CGRect(x: 16, y: top, width: view.bounds.width - 32, height: max(1, foot - top))
        guard room.width > 1, room.size != fitted else { return }
        fitted = room.size
        fit(in: room)
    }

    /// Shows all of the picture in what the words and the tools leave.
    private func fit(in room: CGRect) {
        let ratio = Double(picture.size.height / picture.size.width)
        let place = CGRect(MediaRect(room).fitting(ratio: ratio))
        scroll.setZoomScale(1, animated: false)
        page.bounds = CGRect(origin: .zero, size: place.size)
        paper.frame = page.bounds
        canvas.frame = page.bounds
        paper.layer.cornerRadius = 14
        paper.layer.cornerCurve = .continuous
        paper.clipsToBounds = true
        scroll.minimumZoomScale = 1
        scroll.maximumZoomScale = 6
        page.frame.origin = .zero
        scroll.contentSize = place.size
        scroll.contentInset = UIEdgeInsets(
            top: place.minY, left: place.minX, bottom: view.bounds.height - place.maxY, right: view.bounds.width - place.maxX)
        scroll.contentOffset = CGPoint(x: -place.minX, y: -place.minY)
    }

    @objc private func painted(_ gesture: MediaPaintGesture) {
        switch gesture.state {
        case .began: canvas.begin(at: gesture.path.first ?? gesture.location(in: canvas))
        case .changed: canvas.move(to: gesture.path)
        case .ended: canvas.end(isKept: true)
        case .cancelled, .failed: canvas.end(isKept: false)
        default: break
        }
    }

    private func changed() {
        let hasPaint = canvas.hasPaint
        doneItem.isEnabled = hasPaint
        undoButton.isEnabled = !canvas.region.marks.isEmpty
    }

    private func takeBack() {
        canvas.undo()
        MidgarHaptics.shared.impact(.light)
    }

    private func finish() {
        let region = canvas.region
        MidgarHaptics.shared.success()
        dismiss(animated: true) { [onDone] in onDone?(region) }
    }

    /// Goes without what was painted, asking first where there is some: nothing else has a copy of it.
    private func leave() {
        guard !canvas.region.marks.isEmpty else { return dismiss(animated: true) }
        let sheet = UIAlertController(title: MediaWords.discardTitle, message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: MediaWords.discard, style: .destructive) { [weak self] _ in self?.dismiss(animated: true) })
        sheet.addAction(UIAlertAction(title: MediaWords.keepPainting, style: .cancel))
        sheet.popoverPresentationController?.barButtonItem = navigationItem.leftBarButtonItem
        present(sheet, animated: true)
    }

    @objc private func leaveByKey() { leave() }
    @objc private func finishByKey() { if doneItem.isEnabled { finish() } }
    @objc private func undoByKey() { takeBack() }

    public override var canBecomeFirstResponder: Bool { true }

    public override var keyCommands: [UIKeyCommand]? {
        [
            UIKeyCommand(title: MediaWords.undo, action: #selector(undoByKey), input: "z", modifierFlags: .command),
            UIKeyCommand(title: MediaWords.done, action: #selector(finishByKey), input: "\r", modifierFlags: .command),
            UIKeyCommand(title: MediaWords.cancel, action: #selector(leaveByKey), input: UIKeyCommand.inputEscape),
        ]
    }

    public override func accessibilityPerformEscape() -> Bool {
        leave()
        return true
    }

    /// The editor in a bar of its own, ready to be presented.
    public func inNavigation() -> UINavigationController {
        let navigation = UINavigationController(rootViewController: self)
        navigation.modalPresentationStyle = .fullScreen
        return navigation
    }
}

extension MediaRegionViewController: UIScrollViewDelegate {
    public func viewForZooming(in scrollView: UIScrollView) -> UIView? { page }

    public func scrollViewDidZoom(_ scrollView: UIScrollView) { canvas.zoom = scrollView.zoomScale }
}

/// One finger or a Pencil drawing a line, with every point the hardware saw between two frames. A second finger that
/// comes down early means the picture is to be moved, and what was begun is taken back.
private final class MediaPaintGesture: UIGestureRecognizer {
    private(set) var path: [CGPoint] = []
    private var finger: UITouch?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard finger == nil, touches.count == 1, let touch = touches.first else {
            state = finger == nil ? .failed : .cancelled
            return
        }
        finger = touch
        path = [touch.location(in: view)]
        state = .began
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }
        path = (event.coalescedTouches(for: finger) ?? [finger]).map { $0.preciseLocation(in: view) }
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .cancelled }

    override func reset() {
        super.reset()
        finger = nil
        path = []
    }
}
#endif
