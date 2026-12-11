#if os(iOS)
import Testing
import UIKit
@testable import MidgarUI

/// The sidebar's pictures: asked of the app once per art, made once per place, cut to the place's shape at its pixels,
/// and let go once their item is no longer listed.
@Suite @MainActor struct MidgarSidebarPicturesTests {
    /// Counts what the app is asked for, and answers slowly enough that every ask below overlaps.
    final class Source: @unchecked Sendable {
        var asked: [String] = []

        func image(_ art: MidgarSidebarArt) async -> UIImage? {
            await MainActor.run { asked.append(art.key) }
            try? await Task.sleep(for: .milliseconds(50))
            return UIGraphicsImageRenderer(size: CGSize(width: 400, height: 600)).image { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 400, height: 600))
            }
        }
    }

    private static func slot(_ key: String = "poster", side: CGFloat = 40, radius: CGFloat = 0) -> MidgarSidebarPictures.Slot {
        MidgarSidebarPictures.Slot(art: MidgarSidebarArt(key, shape: .poster), size: CGSize(width: side, height: side * 1.5), radius: radius, scale: 3)
    }

    @Test func asksTheAppOnceAndMakesEachPlaceOnce() async {
        let source = Source()
        let pictures = MidgarSidebarPictures()
        pictures.source = { await source.image($0) }
        let small = Self.slot()
        let large = Self.slot(side: 80)
        async let first = pictures.picture(small)
        async let second = pictures.picture(small)
        async let third = pictures.picture(large)
        let made = await [first, second, third]
        #expect(made.allSatisfy { $0 != nil })
        #expect(source.asked == ["poster"])
        #expect(pictures.madeCount == 2)
        #expect(pictures.ready(small) === made[0])
        _ = await pictures.picture(small)
        #expect(pictures.madeCount == 2)
    }

    @Test func cropsShrinksAndRoundsToThePlace() throws {
        let tall = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 900)).image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 300, height: 900))
        }
        let slot = MidgarSidebarPictures.Slot(art: MidgarSidebarArt("face", shape: .circle), size: CGSize(width: 40, height: 40), radius: 20, scale: 3)
        let made = MidgarSidebarPictures.render(tall, in: slot)
        let bitmap = try #require(made.cgImage)
        #expect(made.size == CGSize(width: 40, height: 40))
        #expect(bitmap.width == 120 && bitmap.height == 120)
        #expect(try alpha(bitmap, x: 1, y: 1) == 0, "a circle's corner is cut away")
        #expect(try alpha(bitmap, x: 60, y: 60) == 255, "a circle's middle is the picture")
        #expect(MidgarSidebarPictures.fill(CGSize(width: 300, height: 900), in: CGRect(x: 0, y: 0, width: 40, height: 40)) == CGRect(x: 0, y: -40, width: 40, height: 120))
        #expect(MidgarSidebarPictures.fit(CGSize(width: 300, height: 900), in: CGRect(x: 0, y: 0, width: 40, height: 40)) == CGRect(x: 13.333333333333332, y: 0, width: 13.333333333333334, height: 40))
    }

    @Test func letsGoOfPicturesNoLongerListed() async {
        let source = Source()
        let pictures = MidgarSidebarPictures()
        pictures.source = { await source.image($0) }
        let kept = Self.slot("kept")
        let gone = Self.slot("gone")
        _ = await pictures.picture(kept)
        _ = await pictures.picture(gone)
        pictures.keep(only: [kept.art])
        #expect(pictures.ready(kept) != nil)
        #expect(pictures.ready(gone) == nil)
        _ = await pictures.picture(gone)
        #expect(source.asked.sorted() == ["gone", "gone", "kept"], "a picture let go is asked for again")
    }

    /// A picture the app had not got yet is asked for again the next time, and once it comes it is kept.
    @Test func aMissingPictureIsAskedForAgain() async {
        let source = Source()
        var answers = [false, true, true]
        let pictures = MidgarSidebarPictures()
        pictures.source = { art in
            let image = await source.image(art)
            return await MainActor.run { answers.removeFirst() } ? image : nil
        }
        let slot = Self.slot()
        #expect(await pictures.picture(slot) == nil)
        #expect(await pictures.picture(slot) != nil)
        #expect(await pictures.picture(slot) != nil)
        #expect(source.asked == ["poster", "poster"])
        #expect(pictures.madeCount == 1)
    }

    @Test func anAppWithoutPicturesGetsNone() async {
        let pictures = MidgarSidebarPictures()
        #expect(await pictures.picture(Self.slot()) == nil)
        #expect(pictures.madeCount == 0)
    }

    @Test func eachShapeFitsItsPlace() {
        #expect(MidgarSidebarStyle.artSize(.wide, height: 40, widest: 56) == CGSize(width: 56, height: 32))
        #expect(MidgarSidebarStyle.artSize(.poster, height: 40, widest: 56) == CGSize(width: 27, height: 40))
        #expect(MidgarSidebarStyle.artSize(.circle, height: 40, widest: 56) == CGSize(width: 40, height: 40))
        #expect(MidgarSidebarStyle.artRadius(.circle, side: 40) == 20)
        #expect(MidgarSidebarStyle.shelfColumns(.poster, largeText: false) == 4)
        #expect(MidgarSidebarStyle.shelfColumns(.poster, largeText: true) == 2)
        #expect(MidgarSidebarStyle.shelfColumns(.wide, largeText: false) == 2)
    }

    private func alpha(_ image: CGImage, x: Int, y: Int) throws -> UInt8 {
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        return pixel[3]
    }
}
#endif
