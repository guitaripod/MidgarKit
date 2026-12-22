#if os(macOS)
import AppKit
import MidgarUI
import SwiftUI

/// Which way the app's interface runs. A test can say otherwise.
@MainActor
enum BoardMacDirection {
    static var override: Bool?

    static var isMirrored: Bool {
        override ?? (NSApplication.shared.userInterfaceLayoutDirection == .rightToLeft)
    }
}

/// A piece of a page on the Mac. Its y grows downwards, and it lays its parts out by itself at the width it is given.
@MainActor
class BoardMacView: NSView {
    let theme: MidgarTheme

    init(theme: MidgarTheme) {
        self.theme = theme
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var isFlipped: Bool {
        true
    }

    /// Lays the view out at a width and answers how tall it is.
    func fit(_ width: CGFloat) -> CGFloat {
        0
    }

    /// Puts a part `x` points from the leading edge of a view that is `full` points wide.
    func place(_ part: NSView, x: CGFloat, y: CGFloat, size: CGSize, in full: CGFloat) {
        let left = BoardMacDirection.isMirrored ? full - x - size.width : x
        part.frame = CGRect(x: left, y: y, width: size.width, height: size.height).integral
    }
}

/// A rounded ground in one of the theme's colours. With Increase Contrast on it gets an outline.
final class BoardMacGround: NSView {
    var color: NSColor {
        didSet { needsDisplay = true }
    }
    private let outline: NSColor
    private let radius: CGFloat
    private let isRaised: Bool

    /// - Parameter isRaised: Whether it always has a fine outline, because it lies over other things.
    init(_ color: NSColor, radius: CGFloat, theme: MidgarTheme, isRaised: Bool = false) {
        self.color = color
        self.radius = radius
        self.isRaised = isRaised
        outline = isRaised ? theme.nsSeparator : theme.nsSecondaryLabel
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsDisplay = true
    }

    override var wantsUpdateLayer: Bool {
        true
    }

    override func updateLayer() {
        layer?.backgroundColor = color.cgColor
        layer?.cornerRadius = min(radius, bounds.height / 2)
        layer?.cornerCurve = .continuous
        layer?.borderColor = outline.cgColor
        layer?.borderWidth = isRaised || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast ? 1 : 0
    }
}

/// Words on a page. They wrap and are as tall as they need to be.
final class BoardMacLabel: NSTextField {
    private var lines = 0

    static func make(_ text: String = "", _ style: MidgarTextStyle, _ color: NSColor, theme: MidgarTheme, weight: Font.Weight? = nil, lines: Int = 0) -> BoardMacLabel {
        let label = BoardMacLabel(wrappingLabelWithString: text)
        label.isSelectable = false
        label.font = weight.map { theme.nsFont(style, weight: $0) } ?? theme.nsFont(style)
        label.textColor = color
        label.lines = lines
        label.maximumNumberOfLines = lines
        label.cell?.truncatesLastVisibleLine = lines > 0
        return label
    }

    /// The room the words take when they may be this wide.
    func size(in width: CGFloat) -> CGSize {
        guard !stringValue.isEmpty, let cell else {
            return .zero
        }
        let wish = cell.cellSize(forBounds: CGRect(x: 0, y: 0, width: width, height: .greatestFiniteMagnitude))
        let line = ceil(("Ag" as NSString).size(withAttributes: [.font: font ?? .systemFont(ofSize: 13)]).height)
        let tallest = lines > 0 ? line * CGFloat(lines) + 1 : .greatestFiniteMagnitude
        return CGSize(width: min(width, ceil(wish.width)), height: min(ceil(wish.height), tallest))
    }

    /// What a screen reader says instead of the words on screen. A control answers for its cell, and the cell is what is read.
    func say(_ words: String) {
        cell?.setAccessibilityValue(words)
    }
}

/// A label as a piece of a page, along the leading edge or in the middle with lines of about equal length. A heading is one for a screen reader too, which can go from one to the next.
final class BoardMacText: BoardMacView {
    /// The role web pages give their headings. AppKit has a name for it only since macOS 26.
    static let headingRole = NSAccessibility.Role(rawValue: "AXHeading")
    let label: BoardMacLabel
    private let isCentred: Bool
    private let isHeading: Bool
    private let widest: CGFloat

    init(_ label: BoardMacLabel, theme: MidgarTheme, isCentred: Bool = false, isHeading: Bool = false, widest: CGFloat = .greatestFiniteMagnitude) {
        self.label = label
        self.isCentred = isCentred
        self.isHeading = isHeading
        self.widest = widest
        super.init(theme: theme)
        label.alignment = isCentred ? .center : .natural
        addSubview(label)
        if isHeading {
            label.staySilent()
            setAccessibilityElement(true)
            setAccessibilityRole(Self.headingRole)
            setAccessibilityLabel(label.stringValue)
        }
    }

    var text: String {
        get { label.stringValue }
        set {
            label.stringValue = newValue
            if isHeading {
                setAccessibilityLabel(newValue)
            }
        }
    }

    override func fit(_ width: CGFloat) -> CGFloat {
        let full = min(width, widest)
        let used = isCentred ? BoardBalance.width(in: full) { label.size(in: $0).height } : full
        let height = label.size(in: used).height
        place(label, x: isCentred ? (width - used) / 2 : 0, y: 0, size: CGSize(width: used, height: height), in: width)
        return height
    }
}

/// Moves a piece in by a little, so that words over and under a card stand in line with those inside it.
final class BoardMacInset: BoardMacView {
    static let edge: CGFloat = 4
    private let piece: BoardMacView

    init(_ piece: BoardMacView) {
        self.piece = piece
        super.init(theme: piece.theme)
        addSubview(piece)
    }

    override func fit(_ width: CGFloat) -> CGFloat {
        let height = piece.fit(width - Self.edge * 2)
        piece.frame = CGRect(x: Self.edge, y: 0, width: width - Self.edge * 2, height: height)
        return height
    }
}

/// Where the keyboard is, and VoiceOver with it.
@MainActor
enum BoardMacFocus {
    /// Does something that takes a control away and leads the keyboard to what the change answers with. Somebody who used the mouse keeps the field they were writing in.
    static func lead(from control: NSView, _ change: () -> NSView?) {
        let isThere = (control.window?.firstResponder as? NSView)?.isDescendant(of: control) == true || NSWorkspace.shared.isVoiceOverEnabled
        let next = change()
        if isThere, let next {
            next.window?.makeFirstResponder(next)
        }
    }
}

extension NSButton {
    /// Lets somebody who speaks to their Mac choose this button by any of these words, where its label says more than it shows.
    func answers(to words: String...) {
        if #available(macOS 14, *) {
            setAccessibilityUserInputLabels(words)
        }
    }
}

/// Pieces one below the other. A hidden one takes no room.
final class BoardMacPile: BoardMacView {
    private(set) var pieces: [(view: BoardMacView, gap: CGFloat)] = []

    /// Shows these pieces, each at a distance from the one above it. Those that were there stay as they are.
    func show(_ new: [(view: BoardMacView, gap: CGFloat)]) {
        for piece in pieces where !new.contains(where: { $0.view === piece.view }) {
            piece.view.removeFromSuperview()
        }
        for piece in new where piece.view.superview !== self {
            addSubview(piece.view)
        }
        pieces = new
    }

    /// The pieces from top to bottom, whatever order they came in.
    override func accessibilityChildren() -> [Any]? {
        NSAccessibility.unignoredChildren(from: pieces.map(\.view).filter { !$0.isHidden })
    }

    override func fit(_ width: CGFloat) -> CGFloat {
        var y: CGFloat = 0
        for piece in pieces where !piece.view.isHidden {
            y += y == 0 ? 0 : piece.gap
            let height = piece.view.fit(width)
            piece.view.frame = CGRect(x: 0, y: y, width: width, height: height)
            y += height
        }
        return y
    }
}

/// A surface that holds pieces, rounded and in the theme's colour, with thin lines between them where they are rows.
final class BoardMacCard: BoardMacView {
    private let ground: BoardMacGround
    private let pile: BoardMacPile
    private let padding: CGFloat
    private var lines: [NSBox] = []
    private let hasLines: Bool

    init(theme: MidgarTheme, padding: CGFloat = 0, hasLines: Bool = true) {
        ground = BoardMacGround(theme.nsSurface, radius: theme.radius.medium, theme: theme)
        pile = BoardMacPile(theme: theme)
        self.padding = padding
        self.hasLines = hasLines
        super.init(theme: theme)
        layer?.cornerRadius = theme.radius.medium
        layer?.masksToBounds = true
        addSubview(ground)
        addSubview(pile)
    }

    func show(_ rows: [BoardMacView], spacing: CGFloat = 1) {
        show(rows.map { ($0, spacing) })
    }

    func show(_ rows: [(view: BoardMacView, gap: CGFloat)]) {
        pile.show(rows)
        lines.forEach { $0.removeFromSuperview() }
        lines = hasLines ? rows.dropFirst().map { _ in line() } : []
    }

    override func fit(_ width: CGFloat) -> CGFloat {
        let inner = pile.fit(width - padding * 2)
        pile.frame = CGRect(x: padding, y: padding, width: width - padding * 2, height: inner)
        ground.frame = CGRect(x: 0, y: 0, width: width, height: inner + padding * 2)
        for (line, piece) in zip(lines, pile.pieces.dropFirst()) {
            place(line, x: theme.spacing.m, y: piece.view.frame.minY - 1, size: CGSize(width: width - theme.spacing.m, height: 1), in: width)
        }
        return inner + padding * 2
    }

    private func line() -> NSBox {
        let line = NSBox()
        line.boxType = .custom
        line.borderWidth = 0
        line.fillColor = theme.nsSeparator
        line.staySilent()
        addSubview(line)
        return line
    }
}

/// Buttons in lines, like words.
final class BoardMacFlow: BoardMacView {
    private let buttons: [BoardMacButton]
    private let isCentred: Bool

    init(_ buttons: [BoardMacButton], theme: MidgarTheme, isCentred: Bool = true) {
        self.buttons = buttons
        self.isCentred = isCentred
        super.init(theme: theme)
        buttons.forEach(addSubview)
    }

    override func fit(_ width: CGFloat) -> CGFloat {
        let flow = BoardFlow(buttons.map { $0.size(in: width) }, in: width, spacing: theme.spacing.s, isCentred: isCentred, isMirrored: BoardMacDirection.isMirrored)
        for (button, frame) in zip(buttons, flow.frames) {
            button.frame = frame.integral
        }
        return flow.height
    }
}
#endif
