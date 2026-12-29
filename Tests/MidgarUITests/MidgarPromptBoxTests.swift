#if os(iOS)
import Testing
import UIKit
@testable import MidgarUI

@Suite @MainActor struct MidgarPromptBoxTests {
    private static let long = "Make a release video for Tailscode 2.3. Every new feature users care about, one after another, and the ones that can be seen first"
    nonisolated private static let sizes: [CGFloat] = [12, 17, 23, 40, 53]

    /// A box the way an app holds it: in the middle of a window, as wide as the margins leave, by a constraint that gives way.
    private struct Stage {
        let window: UIWindow
        let box: MidgarPromptBox

        @MainActor func settle() {
            for _ in 0..<3 {
                box.setNeedsLayout()
                window.layoutIfNeeded()
            }
        }

        @MainActor func type(_ words: String) {
            let range = box.field.selectedRange
            if box.textView(box.field, shouldChangeTextIn: range, replacementText: words) {
                box.field.text = (box.text as NSString).replacingCharacters(in: range, with: words)
                box.field.selectedRange = NSRange(location: range.location + (words as NSString).length, length: 0)
                box.textViewDidChange(box.field)
            }
            settle()
        }
    }

    private func stage(width: CGFloat = 390, height: CGFloat = 844, font: CGFloat = 17, leading: Bool = true) -> Stage {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: height))
        window.backgroundColor = .systemBackground
        let style = MidgarPromptBoxStyle(ink: .label, quiet: .secondaryLabel, accent: .systemTeal, onAccent: .systemBackground, spark: .systemYellow)
        let box = MidgarPromptBox(
            style: style, empty: MidgarPromptFace(symbol: "sparkles", label: "Ideas"), written: MidgarPromptFace(label: "Send", held: "Say it better"),
            font: .systemFont(ofSize: font), leading: leading ? UIAction(title: "Add") { _ in } : nil
        )
        box.hint = "What do you want to show?"
        box.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(box)
        let fill = box.widthAnchor.constraint(equalTo: window.widthAnchor, constant: -32)
        fill.priority = .defaultHigh
        NSLayoutConstraint.activate([
            fill, box.centerXAnchor.constraint(equalTo: window.centerXAnchor), box.bottomAnchor.constraint(equalTo: window.bottomAnchor, constant: -300),
            box.topAnchor.constraint(greaterThanOrEqualTo: window.topAnchor, constant: 8),
        ])
        window.isHidden = false
        let stage = Stage(window: window, box: box)
        stage.settle()
        return stage
    }

    @Test(arguments: sizes) func neverGrowsSideways(font: CGFloat) {
        let stage = stage(font: font)
        defer { stage.window.isHidden = true }
        #expect(stage.box.frame.width == 358)
        for words in ["", "a", "show the globe", Self.long, String(repeating: "m", count: 900), String(repeating: "a\n", count: 40)] {
            stage.box.text = words
            stage.settle()
            #expect(stage.box.frame.width == 358 && stage.box.frame.minX == 16, "\(words.prefix(12)) \(stage.box.frame)")
            #expect(stage.box.bounds.contains(stage.box.field.convert(stage.box.field.bounds, to: stage.box)))
        }
    }

    @Test func takesTheWholeWidthFromTheSecondLineAndComesBack() {
        let stage = stage()
        defer { stage.window.isHidden = true }
        let box = stage.box
        #expect(box.frame.height == 52 && box.shape == .line)
        stage.type("show the globe")
        #expect(box.frame.height == 52 && box.shape == .line)
        let narrow = box.field.frame.width
        stage.type(" " + Self.long)
        #expect(box.shape == .page && box.field.frame.width > narrow)
        let needed = box.field.sizeThatFits(CGSize(width: box.field.bounds.width, height: .greatestFiniteMagnitude)).height
        #expect(needed <= box.field.bounds.height + 1 && !box.field.panGestureRecognizer.isEnabled, "words are out of sight")
        #expect(box.field.contentOffset.y == 0)
        #expect(!box.field.convert(box.field.bounds, to: box).intersects(box.button.convert(box.button.bounds, to: box)))
        box.text = ""
        stage.settle()
        #expect(box.frame.height == 52 && box.shape == .line)
    }

    @Test func scrollsPastItsMostLinesAndFadesTheEdge() {
        let stage = stage()
        defer { stage.window.isHidden = true }
        stage.box.text = String(repeating: "one more line\n", count: 30)
        stage.settle()
        let line = stage.box.font.lineHeight
        #expect(stage.box.field.bounds.height <= (line * 6).rounded(.up) + 2)
        #expect(stage.box.field.contentSize.height > stage.box.field.bounds.height)
        #expect(stage.box.field.layer.mask != nil && stage.box.field.panGestureRecognizer.isEnabled)
        stage.box.text = "short"
        stage.settle()
        #expect(stage.box.field.layer.mask == nil)
    }

    @Test func staysUnderTheTopOfALowScreen() {
        let stage = stage(width: 844, height: 420)
        defer { stage.window.isHidden = true }
        stage.box.text = String(repeating: "one more line\n", count: 30)
        stage.settle()
        #expect(stage.box.frame.minY >= 8 && stage.box.frame.maxY == 120, "\(stage.box.frame)")
        #expect(stage.box.field.layer.mask != nil)
    }

    @Test(arguments: sizes) func theHintStandsWhereTheCaretDoes(font: CGFloat) {
        let stage = stage(font: font)
        defer { stage.window.isHidden = true }
        let box = stage.box
        let caret = box.field.convert(box.field.caretRect(for: box.field.beginningOfDocument), to: box)
        let hint = box.placeholder.convert(box.placeholder.bounds, to: box), button = box.button.convert(box.button.bounds, to: box)
        #expect(abs(caret.midY - hint.midY) <= 1.5 && abs(hint.midY - button.midY) <= 1.5, "caret \(caret) hint \(hint) button \(button)")
    }

    @Test func aParagraphJoinsLinesKeepsItsLimitAndSendsOnReturn() {
        let stage = stage()
        defer { stage.window.isHidden = true }
        let box = stage.box
        box.isOneParagraph = true
        box.most = 20
        var pressed: [String] = [], changes = 0
        box.onPress = { pressed.append($0) }
        box.onChange = { changes += 1 }
        stage.type("\n")
        #expect(pressed.isEmpty && box.text.isEmpty)
        stage.type("show\nthe\n👨‍👩‍👧 globe and more")
        #expect(box.text == "show the 👨‍👩‍👧 globe and" && box.text.count == 20)
        #expect(changes == 1, "a cut paste was told \(changes) times")
        stage.type("d")
        #expect(box.text.count == 20)
        stage.type("\n")
        #expect(pressed == ["show the 👨‍👩‍👧 globe and"])
        box.field.selectedRange = NSRange(location: 0, length: 4)
        stage.type("film\nit all")
        #expect(box.text == "film the 👨‍👩‍👧 globe and")
    }

    @Test func theButtonSaysWhatItDoes() {
        let stage = stage()
        defer { stage.window.isHidden = true }
        let box = stage.box
        box.fewest = 2
        var pressed: [String] = []
        box.onPress = { pressed.append($0) }
        #expect(box.button.accessibilityLabel == "Ideas" && box.button.accessibilityCustomActions == nil)
        box.button.sendActions(for: .touchUpInside)
        box.text = " a "
        #expect(box.button.accessibilityLabel == "Ideas")
        box.text = " ab "
        #expect(box.button.accessibilityLabel == "Send" && box.button.accessibilityCustomActions?.count == 1)
        box.button.sendActions(for: .touchUpInside)
        #expect(pressed == ["", "ab"])
    }

    @Test func thePlusIsOnlyItsSymbolAndRunsItsAction() throws {
        var pressed = 0
        let style = MidgarPromptBoxStyle(ink: .label, quiet: .secondaryLabel, accent: .systemTeal, onAccent: .systemBackground, spark: .systemYellow)
        let face = MidgarPromptFace(label: "Send")
        let box = MidgarPromptBox(style: style, empty: face, written: face, font: .systemFont(ofSize: 17), leading: UIAction(title: "Add a recording") { _ in pressed += 1 })
        let plus = try #require(box.plus)
        plus.updateConfiguration()
        #expect(plus.configuration?.title == nil && plus.configuration?.image != nil && plus.accessibilityLabel == "Add a recording")
        plus.sendActions(for: .primaryActionTriggered)
        #expect(pressed == 1)
        #expect(stage(leading: false).box.plus == nil)
    }
}
#endif
