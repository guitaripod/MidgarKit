#if canImport(UIKit) && os(iOS)
import UIKit

/// Where somebody writes what they want: a capsule of glass with an optional plus, their words and one button. It is
/// Tailscode's message box without the chat around it.
///
/// It grows with its words and never sideways. The words live in a text view that always scrolls, because one that does
/// not asks the layout for the width of everything written on one line, and a box held only by its margins then grows
/// off both edges of the screen.
@available(iOS 17.0, *)
@MainActor
public final class MidgarPromptBox: UIView {
    /// The button was pressed, or Return where it sends. The words are trimmed, and empty while the box counts as empty.
    public var onPress: ((String) -> Void)?
    /// The button was held on a face that names what holding does.
    public var onHold: ((String) -> Void)?
    /// Writing began.
    public var onBegin: (() -> Void)?
    /// Somebody changed the words. Words the app puts in are not told.
    public var onChange: (() -> Void)?

    /// The menu the plus button opens, when there is more than one thing to add.
    public var plusMenu: UIMenu? {
        didSet {
            if let plus, let plusMenu {
                plus.menu = plusMenu
                plus.showsMenuAsPrimaryAction = true
            }
        }
    }

    /// What the button does while there are no words, and once there are.
    public var emptyFace: MidgarPromptFace { didSet { tell() } }
    public var writtenFace: MidgarPromptFace { didSet { tell() } }
    /// The fewest characters that count as words.
    public var fewest = 1 { didSet { tell() } }
    /// The most characters the box takes. What is pasted beyond them is cut.
    public var most: Int?
    /// Whether what is written is one paragraph: Return presses the button, and pasted lines are joined.
    public var isOneParagraph = false {
        didSet {
            field.returnKeyType = isOneParagraph ? .go : .default
            field.enablesReturnKeyAutomatically = isOneParagraph
        }
    }
    /// The most lines the box grows to before its words scroll.
    public var mostLines = 6 { didSet { fit() } }

    /// What the empty box says, which is also its name for VoiceOver.
    public var hint: String? {
        get { placeholder.text }
        set {
            placeholder.text = newValue
            field.accessibilityLabel = newValue
        }
    }

    public var font: UIFont {
        didSet {
            guard font != oldValue else { return }
            dress()
        }
    }

    /// The words as they stand.
    public var text: String {
        get { field.text ?? "" }
        set {
            guard newValue != text else { return }
            field.text = newValue
            changed(animated: true)
        }
    }

    /// Names the words for a test.
    public var fieldIdentifier: String? {
        get { field.accessibilityIdentifier }
        set { field.accessibilityIdentifier = newValue }
    }

    /// The middle of the button, in the coordinates of a view around the box.
    public func buttonCenter(in view: UIView) -> CGPoint { button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: view) }

    let field = UITextView()
    let placeholder = UILabel()
    let button: MidgarPromptButton
    private(set) var shape = MidgarPromptShape.line
    private let style: MidgarPromptBoxStyle
    let plus: UIButton?
    private let glass = MidgarGlass.effectView(fallback: .systemThinMaterial)
    private let fade = MidgarPromptFade()
    private var line: [NSLayoutConstraint] = []
    private var page: [NSLayoutConstraint] = []
    private var air: [NSLayoutConstraint] = []
    private var tall: NSLayoutConstraint!
    private var natural: CGFloat = 0
    private var fittedWidth: CGFloat = 0
    private var wasWritten = false

    /// How far words and the plus stand from the box's edge.
    private static let margin: CGFloat = 16
    private static let gap: CGFloat = 4
    private static let plusSide: CGFloat = 40
    /// How strongly the words hold the height they ask for: less than a keyboard's layout guide holds its place, or a
    /// box with no room above it would push the guide down and slide under the keyboard.
    private static let yielding = UILayoutPriority.defaultHigh - 10

    /// - Parameter leading: what the button at the leading end does; the box has none without it.
    public init(style: MidgarPromptBoxStyle, empty: MidgarPromptFace, written: MidgarPromptFace, font: UIFont, leading: UIAction? = nil) {
        self.style = style
        self.font = font
        emptyFace = empty
        writtenFace = written
        button = MidgarPromptButton(style: style)
        plus = leading.map { _ in UIButton(configuration: .plain()) }
        super.init(frame: .zero)
        glass.layer.cornerRadius = style.metrics.least / 2
        glass.layer.cornerCurve = .continuous
        if #available(iOS 26.0, *) { glass.cornerConfiguration = .corners(radius: .fixed(style.metrics.least / 2)) } else { glass.clipsToBounds = true }
        buildWords()
        buildPlus(leading)
        button.addAction(UIAction { [weak self] _ in self?.press() }, for: .touchUpInside)
        button.onHold = { [weak self] in
            guard let self else { return }
            onHold?(words)
        }
        place()
        dress()
        tell()
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        tap.delegate = self
        addGestureRecognizer(tap)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @discardableResult
    public override func becomeFirstResponder() -> Bool { field.becomeFirstResponder() }

    @discardableResult
    public override func resignFirstResponder() -> Bool { field.resignFirstResponder() }

    public override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.width != fittedWidth {
            fittedWidth = bounds.width
            fit()
        }
        settle()
    }
}

// MARK: What it is made of

@available(iOS 17.0, *)
extension MidgarPromptBox {
    private func buildWords() {
        field.backgroundColor = .clear
        field.textColor = style.ink
        field.tintColor = style.accent
        field.textContainerInset = UIEdgeInsets(top: 1, left: 0, bottom: 1, right: 0)
        field.textContainer.lineFragmentPadding = 0
        field.contentInsetAdjustmentBehavior = .never
        field.showsVerticalScrollIndicator = false
        field.isScrollEnabled = true
        field.delegate = self
        placeholder.textColor = style.quiet
        placeholder.isAccessibilityElement = false
        placeholder.adjustsFontSizeToFitWidth = true
        placeholder.minimumScaleFactor = 0.7
        placeholder.setContentCompressionResistancePriority(.fittingSizeLevel, for: .horizontal)
    }

    private func buildPlus(_ leading: UIAction?) {
        guard let plus, let leading else { return }
        plus.configuration?.image = leading.image
            ?? UIImage(systemName: "plus", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold))
        plus.configuration?.contentInsets = .zero
        plus.configuration?.baseForegroundColor = style.quiet
        plus.accessibilityLabel = leading.title
        plus.addAction(leading, for: .primaryActionTriggered)
    }

    private func place() {
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)
        let content = glass.contentView
        for part in [placeholder, field, plus, button].compactMap(\.self) {
            part.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(part)
        }
        tall = field.heightAnchor.constraint(equalToConstant: 0)
        tall.priority = Self.yielding
        let top = field.topAnchor.constraint(equalTo: content.topAnchor), bottom = field.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        air = [top, bottom]
        let beside = plus.map { field.leadingAnchor.constraint(equalTo: $0.trailingAnchor, constant: Self.gap) }
            ?? field.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: Self.margin)
        line = [
            bottom, beside,
            field.trailingAnchor.constraint(equalTo: button.leadingAnchor, constant: -2 * Self.gap),
            button.centerYAnchor.constraint(equalTo: field.centerYAnchor),
        ]
        page = [
            field.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: Self.margin),
            field.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -Self.margin),
            field.bottomAnchor.constraint(equalTo: button.topAnchor, constant: -5),
            button.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -style.metrics.inset),
        ]
        var always = [
            glass.leadingAnchor.constraint(equalTo: leadingAnchor), glass.trailingAnchor.constraint(equalTo: trailingAnchor),
            glass.topAnchor.constraint(equalTo: topAnchor), glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            top, tall!,
            button.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -style.metrics.inset),
            placeholder.leadingAnchor.constraint(equalTo: field.leadingAnchor, constant: 2),
            placeholder.trailingAnchor.constraint(lessThanOrEqualTo: field.trailingAnchor),
            placeholder.topAnchor.constraint(equalTo: field.topAnchor, constant: 1),
        ]
        if let plus {
            always += [
                plus.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: (style.metrics.least - Self.plusSide) / 2),
                plus.centerYAnchor.constraint(equalTo: button.centerYAnchor),
                plus.widthAnchor.constraint(equalToConstant: Self.plusSide), plus.heightAnchor.constraint(equalToConstant: Self.plusSide),
            ]
        }
        NSLayoutConstraint.activate(always + line)
    }

    /// One line of words at the size in force, with the point the field keeps over and under it.
    private var oneLine: CGFloat { font.lineHeight.rounded(.up) + 2 }

    private func dress() {
        field.font = font
        placeholder.font = font
        let over = max(style.metrics.inset, (style.metrics.least - oneLine) / 2)
        air[0].constant = over
        air[1].constant = -over
        fit()
    }
}

// MARK: How large it is

@available(iOS 17.0, *)
extension MidgarPromptBox {
    /// The room the words have on the line they share with the buttons.
    private var lineRoom: CGFloat {
        let ahead = plus == nil ? Self.margin : (style.metrics.least - Self.plusSide) / 2 + Self.plusSide + Self.gap
        return max(1, bounds.width - ahead - 2 * Self.gap - style.metrics.button - style.metrics.inset)
    }

    private var settledShape: MidgarPromptShape {
        let words = field.textStorage
        let breaks = words.length > MidgarPromptShape.mostOnALine || words.string.contains(where: \.isNewline)
        let width = breaks || words.length == 0 ? 0 : words.boundingRect(
            with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil
        ).width.rounded(.up)
        return shape.settled(width: width, room: lineRoom - 1, breaks: breaks)
    }

    /// Takes the shape and the height the words ask for. The rest scrolls.
    private func fit(animated: Bool = false) {
        guard bounds.width > 0 else {
            tall.constant = oneLine
            return
        }
        let next = settledShape, reshapes = next != shape
        shape = next
        let width = next == .line ? lineRoom : max(1, bounds.width - 2 * Self.margin)
        natural = field.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        let height = MidgarPromptShape.height(natural: natural, oneLine: oneLine, lineHeight: font.lineHeight, mostLines: mostLines)
        guard reshapes || abs(tall.constant - height) > 0.5 else { return settle() }
        let change = {
            if reshapes {
                NSLayoutConstraint.deactivate(next == .line ? self.page : self.line)
                NSLayoutConstraint.activate(next == .line ? self.line : self.page)
            }
            self.tall.constant = height
        }
        guard animated, window != nil, !UIAccessibility.isReduceMotionEnabled else { return change() }
        UIView.animate(
            withDuration: 0.34, delay: 0, usingSpringWithDamping: 0.86, initialSpringVelocity: 0,
            options: [.allowUserInteraction, .beginFromCurrentState]
        ) {
            change()
            (self.superview ?? self).layoutIfNeeded()
        } completion: { [weak self] _ in self?.keepCaretInView() }
    }

    /// Whether there are more words than are seen, which holds as well where the screen gave the box less than it asked for.
    private var overflows: Bool { natural > field.bounds.height + 1 }

    /// Puts words that fit back at the top, and fades those that do not. A text view that always scrolls can be left a
    /// line down when the caret is followed a moment before the box grows to hold it, or let a finger pull at them.
    private func settle() {
        if field.panGestureRecognizer.isEnabled != overflows { field.panGestureRecognizer.isEnabled = overflows }
        if !overflows, field.contentOffset.y != 0 { field.contentOffset.y = 0 }
        fade.refresh(on: field, overflows: overflows)
    }

    /// A box that changed height under a caret puts the line being written back in sight.
    private func keepCaretInView() {
        guard overflows, field.isFirstResponder else { return }
        field.scrollRangeToVisible(field.selectedRange)
    }
}

// MARK: What is written

@available(iOS 17.0, *)
extension MidgarPromptBox: UITextViewDelegate, UIGestureRecognizerDelegate {
    /// The words without the space around them, or none while there are too few to count.
    private var words: String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count >= fewest ? trimmed : ""
    }

    private func tell() {
        let isWritten = !words.isEmpty
        button.show(isWritten ? writtenFace : emptyFace, arms: isWritten && !wasWritten)
        wasWritten = isWritten
        placeholder.isHidden = !text.isEmpty
    }

    private func changed(animated: Bool) {
        tell()
        fit(animated: animated)
    }

    private func press() {
        guard button.isEnabled else { return }
        onPress?(words)
    }

    @objc private func tapped() { field.becomeFirstResponder() }

    /// The glass around the words asks for them too; the words place their own caret and the buttons keep their taps.
    public func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let view = touch.view else { return true }
        return !(view is UIControl) && !view.isDescendant(of: field)
    }

    public func textViewDidBeginEditing(_ textView: UITextView) { onBegin?() }

    public func textViewDidChange(_ textView: UITextView) {
        changed(animated: true)
        onChange?()
    }

    public func scrollViewDidScroll(_ scrollView: UIScrollView) { fade.refresh(on: field, overflows: overflows) }

    public func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText added: String) -> Bool {
        if isOneParagraph, added == "\n" {
            if !words.isEmpty { press() }
            return false
        }
        let taken = accepted(added, over: range)
        guard taken != added else { return true }
        guard !taken.isEmpty else { return false }
        put(taken, over: range)
        return false
    }

    /// What the box takes of words that would replace `range`.
    private func accepted(_ added: String, over range: NSRange) -> String {
        guard !added.isEmpty else { return added }
        let joined = isOneParagraph && added.contains(where: \.isNewline)
            ? added.split(whereSeparator: \.isNewline).joined(separator: " ") : added
        guard let most else { return joined }
        let replaced = Range(range, in: text).map { text[$0].count } ?? 0
        return String(joined.prefix(max(0, most - text.count + replaced)))
    }

    /// Puts words in the place of a range the way typing does, so they can be undone and the caret stands after them.
    private func put(_ words: String, over range: NSRange) {
        guard let start = field.position(from: field.beginningOfDocument, offset: range.location),
            let end = field.position(from: start, offset: range.length),
            let place = field.textRange(from: start, to: end)
        else { return }
        field.replace(place, withText: words)
    }
}
#endif
