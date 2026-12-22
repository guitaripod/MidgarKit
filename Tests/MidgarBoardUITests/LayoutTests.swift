import CoreGraphics
import Foundation
@testable import MidgarBoardUI
import Testing

@Suite("Boxes in lines")
struct LayoutTests {
    private func flow(_ widths: [CGFloat], in width: CGFloat, isCentred: Bool = true, isMirrored: Bool = false) -> BoardFlow {
        BoardFlow(widths.map { CGSize(width: $0, height: 40) }, in: width, spacing: 8, isCentred: isCentred, isMirrored: isMirrored)
    }

    /// How many boxes stand in each line.
    private func lines(_ flow: BoardFlow) -> [Int] {
        Dictionary(grouping: flow.frames, by: \.midY).sorted { $0.key < $1.key }.map(\.value.count)
    }

    @Test("every box is inside, none over another", arguments: [200, 260, 320, 380, 600] as [CGFloat])
    func fits(width: CGFloat) {
        for isMirrored in [false, true] {
            for isCentred in [false, true] {
                let flow = flow([118, 146, 96, 188, 132, 40, 300], in: width, isCentred: isCentred, isMirrored: isMirrored)
                #expect(flow.frames.count == 7)
                #expect(flow.frames.allSatisfy { $0.minX >= -0.01 && $0.maxX <= width + 0.01 && $0.maxY <= flow.height })
                for (index, one) in flow.frames.enumerated() {
                    #expect(!flow.frames[(index + 1)...].contains { $0.insetBy(dx: 0.5, dy: 0.5).intersects(one) })
                }
            }
        }
    }

    @Test("centred lines are about equally long, and never more of them for it")
    func balanced() {
        #expect(lines(flow([100, 100, 100, 100], in: 340)) == [2, 2])
        #expect(lines(flow([100, 100, 100, 100], in: 340, isCentred: false)) == [3, 1])
        #expect(lines(flow([100, 100], in: 340)) == [2])
    }

    @Test("right to left is the mirror image")
    func mirrored() {
        let width: CGFloat = 320
        let plain = flow([118, 146, 96, 188], in: width, isCentred: false)
        let mirrored = flow([118, 146, 96, 188], in: width, isCentred: false, isMirrored: true)
        for (one, other) in zip(plain.frames, mirrored.frames) {
            #expect(abs(one.minX - (width - other.maxX)) < 0.01 && one.minY == other.minY)
        }
    }

    @Test("a box wider than the page is made to fit, and no boxes take no room")
    func extremes() {
        #expect(flow([500], in: 200).frames.first?.width == 200)
        #expect(flow([], in: 200).height == 0)
    }

    @Test("a text is made as narrow as its lines allow")
    func balance() {
        let words: CGFloat = 700
        let width = BoardBalance.width(in: 300) { ceil(words / $0) * 20 }
        #expect(width < 240 && width >= words / 3)
        #expect(BoardBalance.width(in: 300) { _ in 20 } <= 300 * 0.31)
    }

    @Test("words run the way their own language runs", arguments: [
        ("Hello", BoardDirection.leftToRight), ("123 שלום", .rightToLeft), ("مرحبا, Marcus", .rightToLeft), ("iPhone לא עובד", .leftToRight), ("时钟慢了", .leftToRight)
    ])
    func direction(text: String, direction: BoardDirection) {
        #expect(BoardDirection(of: text) == direction)
    }

    @Test("a text without letters has no direction", arguments: ["", "123", "😀 !", "\n"])
    func noDirection(text: String) {
        #expect(BoardDirection(of: text) == nil)
    }

    @Test("web pages and email addresses are links, everything else stays words")
    func links() {
        let text = "See https://midgarcorp.cc/solar-beam and http://example.com, call 040 1234567, open myapp://settings.now or mail me@example.com."
        #expect(BoardLinks.find(in: text).map(\.url.absoluteString) == ["https://midgarcorp.cc/solar-beam", "http://example.com", "mailto:me@example.com"])
        #expect(BoardLinks.find(in: "It crashed").isEmpty)
        #expect(BoardLinks.find(in: "It crashed... twice. In 2.4.0.").isEmpty)
        #expect(BoardLinks.find(in: "Look:midgarcorp.cc").map(\.url.host) == ["midgarcorp.cc"])
        #expect(BoardLinks.find(in: "It is at http://localhost:3000/map").map(\.url.absoluteString) == ["http://localhost:3000/map"])
    }

    // MARK: Where somebody was on a page

    /// Rows under one another, each with its number.
    private func rows(_ heights: [CGFloat], gap: CGFloat = 10) -> [(row: Int, frame: CGRect)] {
        var top: CGFloat = 0
        return heights.enumerated().map { number, height in
            defer { top += height + gap }
            return (number, CGRect(x: 0, y: top, width: 100, height: height))
        }
    }

    @Test("the first row that can be seen keeps as much of itself above the edge as it had, however tall it became")
    func spot() throws {
        let (wide, narrow) = (rows([40, 80, 40, 40]), rows([80, 200, 80, 40]))
        let spot = try #require(BoardSpot(in: wide, edge: 90))
        #expect(spot.row == 1)
        #expect(spot.edge(at: wide[1].frame) == 90)
        #expect(spot.edge(at: narrow[1].frame) == narrow[1].frame.minY + 100)
    }

    @Test("a row that begins below the edge keeps its distance to it")
    func between() throws {
        let (wide, narrow) = (rows([40, 80]), rows([90, 200]))
        let spot = try #require(BoardSpot(in: wide, edge: 44))
        #expect(spot.row == 1)
        #expect(spot.edge(at: narrow[1].frame) == narrow[1].frame.minY - 6)
        #expect(try #require(BoardSpot(in: wide, edge: -30)).edge(at: narrow[0].frame) == -30)
    }

    @Test("past the last row there is nothing to go back to, and a row without a height does no harm")
    func outside() throws {
        #expect(BoardSpot(in: rows([40, 80]), edge: 200) == nil)
        #expect(BoardSpot(in: rows([]), edge: 0) == nil)
        let flat = try #require(BoardSpot(in: rows([0, 20]), edge: -5))
        #expect(flat.edge(at: CGRect(x: 0, y: 50, width: 100, height: 30)) == 45)
    }
}
