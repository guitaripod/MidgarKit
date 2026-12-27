#if os(iOS)
import MidgarMedia
import MidgarUI
import UIKit

/// Everything the next picture can be told besides the words: which model makes it, and that model's own controls. It is
/// drawn from what the model declares, so a control a service adds is here without the app knowing of it.
public final class MediaOptionsViewController: UIViewController {
    /// Called at every change with the whole of it.
    public var onChange: ((MediaRecipe) -> Void)?
    /// Opens the painting of a region, for a model that takes one. Without somebody to ask, it is not offered.
    public var onRegion: (() -> Void)?

    private let models: [MediaModel]
    private let hasReference: Bool
    private let price: (Int) -> String
    private let look: MediaStageLook
    private var recipe: MediaRecipe
    private let stack = UIStackView()
    private let scroll = UIScrollView()
    private var painters: [() -> Void] = []
    private lazy var resetItem = UIBarButtonItem(
        title: MediaWords.reset, primaryAction: UIAction { [weak self] _ in self?.reset() })

    /// `price` says what a number of the app's own units is called, such as "2 edits".
    public init(
        models: [MediaModel], recipe: MediaRecipe, hasReference: Bool, look: MediaStageLook, price: @escaping (Int) -> String
    ) {
        self.models = models
        self.recipe = recipe
        self.hasReference = hasReference
        self.look = look
        self.price = price
        super.init(nibName: nil, bundle: nil)
        title = MediaWords.options
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not available") }

    private var model: MediaModel? { models.first { $0.id == recipe.model } ?? models.first }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = look.ground
        view.tintColor = look.accent
        navigationItem.leftBarButtonItem = resetItem
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            systemItem: .done, primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) })
        navigationItem.rightBarButtonItem?.tintColor = look.accent
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.alwaysBounceVertical = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        view.addSubview(scroll)
        let guide = scroll.contentLayoutGuide, room = scroll.frameLayoutGuide
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor), scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: guide.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -20),
            stack.widthAnchor.constraint(equalTo: room.widthAnchor, constant: -40),
        ])
        build()
    }

    private func build() {
        painters = []
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if models.count > 1 {
            head(MediaWords.model)
            for model in models { add(card(for: model)) }
        }
        guard let model else { return }
        let controls = model.controls(hasReference: hasReference)
        for control in controls.main + controls.more { build(control) }
        paint()
    }

    private func head(_ words: String) {
        let label = UILabel()
        label.text = words
        label.font = look.strong()
        label.adjustsFontForContentSizeCategory = true
        label.textColor = look.label
        label.numberOfLines = 0
        label.accessibilityTraits = .header
        if let last = stack.arrangedSubviews.last { stack.setCustomSpacing(26, after: last) }
        stack.addArrangedSubview(label)
    }

    private func add(_ view: UIView) { stack.addArrangedSubview(view) }

    private func build(_ control: MediaControl) {
        switch control.kind {
        case .choice:
            head(MediaWords.control(control))
            let choice = MediaChoiceView(control, look: look)
            choice.onPick = { [weak self] value in self?.set(control, to: value) }
            add(choice)
            painters.append { [weak self, weak choice] in
                guard let self, let model = self.model else { return }
                choice?.show(self.recipe.value(of: control), open: self.recipe.open(control, in: model)) { option in
                    guard control.hasPrices else { return nil }
                    return self.price(self.recipe.price(in: model, with: control, at: option.value))
                }
            }
        case .toggle: buildSwitch(control)
        case .range: buildSlider(control)
        case .region:
            guard onRegion != nil else { return }
            head(MediaWords.control(control))
            add(regionButton())
        }
    }

    private func buildSwitch(_ control: MediaControl) {
        let label = UILabel()
        label.text = MediaWords.control(control)
        label.font = look.strong()
        label.adjustsFontForContentSizeCategory = true
        label.textColor = look.label
        label.numberOfLines = 0
        label.isAccessibilityElement = false
        let toggle = UISwitch()
        toggle.onTintColor = look.accent
        toggle.accessibilityLabel = label.text
        toggle.addAction(
            UIAction { [weak self, weak toggle] _ in self?.set(control, to: .flag(toggle?.isOn ?? false)) }, for: .valueChanged)
        toggle.setContentCompressionResistancePriority(.required, for: .horizontal)
        let row = UIStackView(arrangedSubviews: [label, toggle])
        row.alignment = .center
        row.spacing = 12
        if let last = stack.arrangedSubviews.last { stack.setCustomSpacing(26, after: last) }
        add(row)
        painters.append { [weak self, weak toggle] in
            guard let self else { return }
            toggle?.isOn = self.recipe.value(of: control).flag ?? false
        }
    }

    private func buildSlider(_ control: MediaControl) {
        head(MediaWords.control(control))
        let slider = UISlider()
        slider.minimumValue = Float(control.least)
        slider.maximumValue = Float(control.most)
        slider.accessibilityLabel = MediaWords.control(control)
        slider.addAction(
            UIAction { [weak self, weak slider] _ in self?.set(control, to: .number(Double(slider?.value ?? 0))) }, for: .valueChanged)
        add(slider)
        painters.append { [weak self, weak slider] in
            guard let self, let number = self.recipe.value(of: control).number else { return }
            if slider?.isTracking == false { slider?.value = Float(number) }
            slider?.accessibilityValue = number.formatted(.number.precision(.fractionLength(0...1)))
        }
    }

    private func regionButton() -> UIButton {
        var face = UIButton.Configuration.gray()
        face.image = UIImage(systemName: "paintbrush.pointed.fill")
        face.imagePadding = 10
        face.cornerStyle = .large
        face.contentInsets = NSDirectionalEdgeInsets(top: 13, leading: 16, bottom: 13, trailing: 16)
        var words = AttributedString(MediaWords.regionButton)
        words.font = look.headline()
        face.attributedTitle = words
        let button = UIButton(configuration: face)
        button.addAction(
            UIAction { [weak self] _ in
                guard let self else { return }
                self.dismiss(animated: true) { [onRegion = self.onRegion] in onRegion?() }
            }, for: .primaryActionTriggered)
        return button
    }

    /// A model with what it is good at and what it costs, one of which is chosen.
    private func card(for model: MediaModel) -> UIView {
        let button = UIButton(configuration: .plain())
        button.contentHorizontalAlignment = .leading
        button.addAction(UIAction { [weak self] _ in self?.choose(model) }, for: .primaryActionTriggered)
        button.midgarLiftsOnHover(cornerRadius: 16)
        painters.append { [weak self, weak button] in
            guard let self, let button else { return }
            let isChosen = model.id == self.model?.id
            button.configuration = self.face(of: model, isChosen: isChosen)
            button.accessibilityTraits = isChosen ? [.button, .selected] : .button
            button.accessibilityLabel = [model.name, self.price(model.price)].joined(separator: ", ")
            button.accessibilityValue = model.summary
        }
        return button
    }

    private func face(of model: MediaModel, isChosen: Bool) -> UIButton.Configuration {
        var face = UIButton.Configuration.plain()
        var name = AttributedString(model.name)
        name.font = look.strong()
        name.foregroundColor = look.label
        var cost = AttributedString("   " + price(model.price))
        cost.font = look.detail()
        cost.foregroundColor = look.secondaryLabel
        face.attributedTitle = name + cost
        if let summary = model.summary {
            var line = AttributedString(summary)
            line.font = look.headline()
            line.foregroundColor = look.secondaryLabel
            face.attributedSubtitle = line
        }
        face.titlePadding = 3
        face.image = UIImage(systemName: isChosen ? "checkmark.circle.fill" : "circle")
        face.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(textStyle: .title3)
        face.imagePadding = 12
        face.baseForegroundColor = isChosen ? look.accent : look.secondaryLabel
        face.contentInsets = NSDirectionalEdgeInsets(top: 13, leading: 14, bottom: 13, trailing: 14)
        face.background.cornerRadius = 16
        face.background.backgroundColor = isChosen ? look.accent.withAlphaComponent(0.12) : look.surface
        face.background.strokeColor = isChosen ? look.accent : look.secondaryLabel.withAlphaComponent(0.2)
        face.background.strokeWidth = isChosen ? 2 : 1
        return face
    }

    private func set(_ control: MediaControl, to value: MediaValue) {
        guard let model else { return }
        recipe.set(control, to: value, in: model)
        paint()
        onChange?(recipe)
    }

    private func choose(_ next: MediaModel) {
        guard next.id != model?.id else { return }
        MidgarHaptics.shared.selection()
        let hasSameControls = next.controls == model?.controls
        recipe = recipe.settled(for: next)
        if hasSameControls { paint() } else { build() }
        onChange?(recipe)
    }

    private func reset() {
        MidgarHaptics.shared.impact(.light)
        recipe.reset()
        paint()
        onChange?(recipe)
    }

    private func paint() {
        painters.forEach { $0() }
        resetItem.isEnabled = model.map { !recipe.isStandard(in: $0) } ?? false
    }

    public override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if previous?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory { paint() }
    }

    /// The sheet ready to be presented: half the screen with the picture still in sight on a phone, all of it for somebody
    /// who reads at an accessibility size, and a popover from `source` where there is room for one.
    public func inSheet(from source: UIView?) -> UINavigationController {
        let navigation = UINavigationController(rootViewController: self)
        navigation.modalPresentationStyle = source == nil ? .pageSheet : .popover
        preferredContentSize = CGSize(width: 400, height: 560)
        if let popover = navigation.popoverPresentationController {
            popover.sourceView = source
            popover.sourceRect = source?.bounds ?? .zero
            popover.permittedArrowDirections = [.down, .up]
        }
        let sheet = navigation.popoverPresentationController?.adaptiveSheetPresentationController ?? navigation.sheetPresentationController
        let isLarge = UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory
        sheet?.detents = isLarge ? [.large()] : [.medium(), .large()]
        sheet?.prefersGrabberVisible = true
        sheet?.prefersScrollingExpandsWhenScrolledToEdge = true
        return navigation
    }
}
#endif
