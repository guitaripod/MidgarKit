#if os(iOS) || os(visionOS)
@testable import MidgarBoardUI
import Testing
import UIKit

@Suite("Rows under one another, and a page that grows a little in every frame") @MainActor
struct PileTests {
    /// A row as tall as it is told to be.
    private final class Block: UIView {
        private(set) var tall: NSLayoutConstraint!

        init(_ height: CGFloat) {
            super.init(frame: .zero)
            tall = heightAnchor.constraint(equalToConstant: height)
            tall.isActive = true
        }

        required init?(coder: NSCoder) {
            nil
        }
    }

    private let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 600))
    private let pile = BoardPile()

    init() {
        window.rootViewController = UIViewController()
        window.isHidden = false
        let root = window.rootViewController!.view!
        pile.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(pile)
        NSLayoutConstraint.activate([pile.topAnchor.constraint(equalTo: root.topAnchor), pile.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20), pile.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20)])
    }

    /// Where the blocks are on the screen, seen from the pile's corner. All of them lie inside the pile, since a screen reader finds nothing outside of a view's bounds.
    private func frames(_ blocks: [Block]) -> [CGRect] {
        window.layoutIfNeeded()
        #expect(pile.subviews.allSatisfy { pile.bounds.contains($0.frame) }, "a row lies outside the pile")
        return blocks.map { $0.convert($0.bounds, to: nil).offsetBy(dx: -pile.frame.minX, dy: -pile.frame.minY) }
    }

    @Test("rows stand under one another at their distances, as wide as the pile")
    func stacking() {
        let blocks = [Block(10), Block(20), Block(30)]
        pile.show([(blocks[0], 99), (blocks[1], 5), (blocks[2], 7)])
        #expect(frames(blocks) == [CGRect(x: 0, y: 0, width: 260, height: 10), CGRect(x: 0, y: 15, width: 260, height: 20), CGRect(x: 0, y: 42, width: 260, height: 30)])
        #expect(pile.bounds.height == 72)
    }

    @Test("an older row joins above, and the others keep their places in the pile")
    func leading() {
        let blocks = [Block(10), Block(20)]
        pile.show([(blocks[0], 8), (blocks[1], 5)])
        _ = frames(blocks)
        let before = blocks.map(\.frame)
        let older = [Block(40), Block(50)]
        pile.lead(with: (older[0], 3))
        _ = frames(older)
        pile.lead(with: (older[1], 6))
        #expect(frames([older[1], older[0]] + blocks).map(\.minY) == [0, 53, 101, 116])
        #expect(blocks.map(\.frame) == before && pile.subviews == [older[1], older[0]] + blocks)
        #expect(pile.bounds.height == 136)
    }

    @Test("a row that grows moves what is below it, and only that")
    func growing() {
        let blocks = [Block(10), Block(20), Block(30)]
        pile.show([(blocks[1], 5), (blocks[2], 5)])
        _ = frames(blocks)
        pile.lead(with: (blocks[0], 0))
        #expect(frames(blocks).map(\.minY) == [0, 15, 40])
        blocks[0].tall.constant = 25
        #expect(frames(blocks).map(\.minY) == [0, 30, 55])
        blocks[1].tall.constant = 40
        #expect(frames(blocks).map(\.minY) == [0, 30, 75])
        #expect(pile.bounds.height == 105)
    }

    @Test("rows can go, come in between and all leave")
    func changing() {
        let blocks = [Block(10), Block(20), Block(30), Block(40)]
        pile.show(blocks[0...2].map { ($0, 2) })
        _ = frames(blocks)
        pile.show([(blocks[1], 2), (blocks[3], 2), (blocks[2], 2)])
        #expect(frames([blocks[1], blocks[3], blocks[2]]).map(\.minY) == [0, 22, 64])
        #expect(blocks[0].superview == nil && pile.bounds.height == 94)
        pile.show([])
        window.layoutIfNeeded()
        #expect(pile.bounds.height == 0)
    }

    @Test("a row that joined above can be touched")
    func touching() {
        let blocks = [Block(100), Block(100)]
        pile.show([(blocks[1], 0)])
        _ = frames(blocks)
        pile.lead(with: (blocks[0], 0))
        _ = frames(blocks)
        #expect(window.hitTest(CGPoint(x: 50, y: pile.frame.minY + 50), with: nil) === blocks[0])
        #expect(window.hitTest(CGPoint(x: 50, y: pile.frame.minY + 150), with: nil) === blocks[1])
        #expect(window.hitTest(CGPoint(x: 50, y: pile.frame.minY + 250), with: nil) === window.rootViewController?.view)
    }

    @Test("rows follow the pile to another width")
    func turning() throws {
        let block = Block(10)
        pile.show([(block, 0)])
        _ = frames([block])
        window.frame.size.width = 500
        #expect(frames([block]).map(\.width) == [460])
    }

    // MARK: The pace

    /// A page a finger can seem to move.
    private final class Page: UIScrollView {
        var isHeld = false
        override var isDragging: Bool { isHeld }
    }

    private func page(at place: CGFloat) -> Page {
        let page = Page(frame: CGRect(x: 0, y: 0, width: 300, height: 600))
        page.contentInsetAdjustmentBehavior = .never
        page.contentSize = CGSize(width: 300, height: 3_000)
        page.contentOffset.y = place
        return page
    }

    @Test("a page grows once it rests, or while a finger moves it, and not while it scrolls by itself")
    func waiting() {
        let page = page(at: 1_000)
        var grown = 0
        let pace = BoardPace(page) { grown += 1; return true }
        for _ in 0...BoardPace.rest { pace.tick() }
        #expect(grown == 1)
        for step in 1...5 {
            page.contentOffset.y = 1_000 - CGFloat(step) * 10
            pace.tick()
        }
        #expect(grown == 1)
        page.isHeld = true
        page.contentOffset.y -= 10
        pace.tick()
        #expect(grown == 2)
    }

    @Test("a page beyond one of its ends finds its way back first", arguments: [-40, 2_440])
    func bouncing(place: CGFloat) {
        let page = page(at: place)
        page.isHeld = true
        var grown = 0
        let pace = BoardPace(page) { grown += 1; return true }
        pace.tick()
        #expect(grown == 0)
    }

    @Test("it runs until there is nothing more to do")
    func ending() {
        let page = page(at: 1_000)
        page.isHeld = true
        var left = 2
        let pace = BoardPace(page) { left -= 1; return left > 0 }
        pace.run()
        #expect(pace.isRunning)
        pace.tick()
        #expect(pace.isRunning && left == 1)
        pace.tick()
        #expect(!pace.isRunning && left == 0)
    }
}
#endif
