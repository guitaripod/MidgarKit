#if os(iOS)
import MidgarBoard
@testable import MidgarBoardUI
import MidgarUI
import Testing
import UIKit

/// The field where a report is written, in the room that a page and a keyboard leave it.
extension OnPhone {
    @Suite("Where the person writes", .serialized) @MainActor
    struct ComposerTests {
        /// What is left of a page once the keyboard is up.
        struct Place: Sendable, CustomTestStringConvertible {
            let testDescription: String
            let width: CGFloat
            let room: CGFloat
            var isLow = false
            var isLarge = false
            var isMirrored = false
        }

        private nonisolated static let places = [
            Place(testDescription: "a large phone", width: 420, room: 426),
            Place(testDescription: "a small phone", width: 375, room: 300),
            Place(testDescription: "a large phone, the largest words", width: 420, room: 400, isLarge: true),
            Place(testDescription: "a small phone, the largest words", width: 375, room: 290, isLarge: true),
            Place(testDescription: "a large phone on its side", width: 912, room: 125, isLow: true),
            Place(testDescription: "a small phone on its side", width: 667, room: 106, isLow: true),
            Place(testDescription: "a large phone on its side, the largest words", width: 912, room: 125, isLow: true, isLarge: true),
            Place(testDescription: "a small phone on its side, the largest words, mirrored", width: 667, room: 106, isLow: true, isLarge: true, isMirrored: true)
        ]

        private static let words = "The clock on the big widget is two minutes behind, and it only catches up when I open the app. I noticed it after the last update, and it is the same on my iPad. The small one is right, and so is the one on the Lock Screen."

        private static func pictures(_ count: Int) -> [MidgarBoardPicture] {
            (0..<count).map { MidgarBoardPicture(id: UUID(), width: $0.isMultiple(of: 2) ? 603 : 1_311, height: $0.isMultiple(of: 2) ? 1_311 : 603) }
        }

        /// The field at the bottom of a window that is never on screen.
        @MainActor
        private final class Bench {
            let composer: BoardComposer
            private let window: UIWindow
            private let host = UIViewController()
            private let width: NSLayoutConstraint

            init(_ place: Place, takesPictures: Bool = true) {
                composer = BoardComposer(theme: MidgarTheme(accent: MidgarColor(lightHex: 0xE8622C, darkHex: 0xFF8A50)).legible(), takesPictures: takesPictures)
                composer.translatesAutoresizingMaskIntoConstraints = false
                width = composer.widthAnchor.constraint(equalToConstant: 100)
                window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1_000, height: 1_000))
                window.rootViewController = host
                window.isHidden = false
                host.view.addSubview(composer)
                NSLayoutConstraint.activate([
                    width,
                    composer.centerXAnchor.constraint(equalTo: host.view.centerXAnchor),
                    composer.bottomAnchor.constraint(equalTo: host.view.bottomAnchor)
                ])
                stand(in: place)
            }

            deinit {
                MainActor.assumeIsolated { window.isHidden = true }
            }

            func stand(in place: Place) {
                if #available(iOS 17, *) {
                    host.traitOverrides.verticalSizeClass = place.isLow ? .compact : .regular
                    host.traitOverrides.preferredContentSizeCategory = place.isLarge ? .accessibilityExtraExtraExtraLarge : .large
                    host.traitOverrides.layoutDirection = place.isMirrored ? .rightToLeft : .leftToRight
                }
                width.constant = min(BoardPage.widest + 16, place.width - 24)
                composer.room = place.room
                settle()
            }

            func write(_ words: String, pictures: [MidgarBoardPicture] = []) {
                composer.show(MidgarBoardDraft(text: words, pictures: pictures))
                settle()
            }

            func settle() {
                for _ in 0..<4 {
                    composer.setNeedsLayout()
                    window.layoutIfNeeded()
                }
            }

            func view(_ identifier: String) throws -> UIView {
                try #require(all(in: composer).first { $0.accessibilityIdentifier == identifier })
            }

            func frame(_ identifier: String) throws -> CGRect {
                let view = try view(identifier)
                return view.convert(view.bounds, to: composer)
            }

            var strip: BoardPictureStrip? {
                all(in: composer).lazy.compactMap { $0 as? BoardPictureStrip }.first
            }

            /// The pictures in the strip, in their order.
            var tiles: [BoardPictureTile] {
                all(in: composer).compactMap { $0 as? BoardPictureTile }.filter { $0.superview != nil }.sorted { $0.convert($0.bounds, to: composer).minX < $1.convert($1.bounds, to: composer).minX }
            }

            private func all(in view: UIView) -> [UIView] {
                [view] + view.subviews.flatMap(all)
            }
        }

        @Test("it fits into the room it has, with a line of the words and every button in it", arguments: places, [0, 1, 4])
        func fits(place: Place, pictures: Int) throws {
            let bench = Bench(place)
            bench.write(Self.words, pictures: Self.pictures(pictures))
            #expect(bench.composer.bounds.height <= place.room, "\(bench.composer.bounds.height) in \(place.room)")
            let field = try #require(bench.view("board.text") as? UITextView)
            #expect(field.bounds.height >= (field.font?.lineHeight ?? 0) + 22)
            #expect(field.bounds.width >= bench.composer.bounds.width * 0.4)
            for name in ["board.text", "board.addPicture", "board.send"] {
                #expect(try bench.composer.bounds.insetBy(dx: -0.5, dy: -0.5).contains(bench.frame(name)), "\(name) sticks out")
            }
            for name in ["board.addPicture", "board.send"] {
                let size = try bench.frame(name).size
                #expect(size.width >= 44 && size.width <= 62 && abs(size.width - size.height) < 1, "\(name) is \(size)")
            }
            if place.isLow || !place.isLarge {
                let lastLine = try bench.frame("board.text").maxY - (ceil(field.font?.lineHeight ?? 0) + 22) / 2
                #expect(try abs(bench.frame("board.send").midY - lastLine) < 2, "the button does not stand beside the last line")
            }
            let strip = try #require(bench.strip)
            #expect(strip.isHidden == (pictures == 0))
            if pictures > 0 {
                #expect(abs(strip.bounds.height - 96) < 1 && strip.contentOffset.y == 0)
            }
        }

        @Test("the words are as high as they need when the phone was turned, and turned back")
        func turned() throws {
            let bench = Bench(Self.places[0])
            bench.write(Self.words, pictures: Self.pictures(1))
            let field = try #require(bench.view("board.text") as? UITextView)
            let upright = field.bounds.size
            bench.stand(in: Self.places[4])
            #expect(field.bounds.width > upright.width && field.bounds.height < upright.height)
            #expect(abs(field.sizeThatFits(CGSize(width: field.bounds.width, height: .greatestFiniteMagnitude)).height - field.bounds.height) < 1)
            bench.stand(in: Self.places[0])
            #expect(field.bounds.size == upright)
        }

        @Test("a picture that is taken out leaves the others as they are and leads a screen reader to the next one, and to the words after the last")
        func removing() throws {
            let listener = BoardListener()
            defer { listener.leave() }
            let bench = Bench(Self.places[0])
            bench.write("", pictures: Self.pictures(3))
            let tiles = bench.tiles
            try #require(tiles.count == 3)
            tiles[1].remover.sendActions(for: .primaryActionTriggered)
            #expect(bench.tiles.elementsEqual([tiles[0], tiles[2]], by: ===))
            #expect(tiles.map(\.name) == [BoardStrings.picture(1, of: 2), BoardStrings.picture(2, of: 3), BoardStrings.picture(2, of: 2)])
            #expect(listener.stops.last?.view === tiles[2].remover)
            tiles[2].remover.sendActions(for: .primaryActionTriggered)
            #expect(listener.stops.last?.view === tiles[0].remover)
            tiles[0].remover.sendActions(for: .primaryActionTriggered)
            #expect(try listener.stops.last?.view === bench.view("board.text"))
            #expect(bench.composer.draft.pictures.isEmpty && bench.strip?.isHidden == true)
        }

        @Test("a children's field has no button for pictures, and its words do not touch the edge", arguments: [places[0], places[4]])
        func kids(place: Place) throws {
            let bench = Bench(place, takesPictures: false)
            bench.write(Self.words)
            #expect(try bench.view("board.addPicture").isHidden)
            #expect(try bench.frame("board.text").minX >= 12)
        }
    }
}
#endif
