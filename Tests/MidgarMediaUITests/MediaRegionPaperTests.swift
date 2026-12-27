import CoreGraphics
import Foundation
import ImageIO
import MidgarMedia
import Testing

@testable import MidgarMediaUI

@Suite struct MediaRegionPaperTests {
    /// The four channels of a pixel of a PNG, counted from the top left.
    private func pixel(_ data: Data, _ x: Int, _ y: Int) throws -> [UInt8] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = try #require(
            CGContext(
                data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setBlendMode(.copy)
        context.draw(image, in: CGRect(x: -x, y: y - image.height + 1, width: image.width, height: image.height))
        return bytes
    }

    private func size(_ data: Data) throws -> [Int] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        return [image.width, image.height]
    }

    @Test func bothFilesAreThePicturesSizeAndSayTheSamePart() throws {
        var region = MediaRegion()
        region.add(.cell(0, isOn: true))
        let mask = try #require(region.mask(width: 301, height: 200))
        #expect(try size(mask.region) == [301, 200])
        #expect(try size(mask.cutout) == [301, 200])
        #expect(try pixel(mask.region, 10, 10) == [255, 255, 255, 255])
        #expect(try pixel(mask.region, 290, 190) == [0, 0, 0, 255])
        #expect(try pixel(mask.cutout, 10, 10)[3] == 0)
        #expect(try pixel(mask.cutout, 290, 190)[3] == 255)
    }

    @Test func aStrokeIsWhereItWasDrawnAndRoundAtItsEnds() throws {
        var region = MediaRegion()
        region.add(.stroke(.init(points: [.init(x: 0.25, y: 0.75), .init(x: 0.75, y: 0.75)], width: 0.1, erases: false)))
        let mask = try #require(region.mask(width: 400, height: 400))
        #expect(try pixel(mask.region, 200, 300)[0] == 255)
        #expect(try pixel(mask.region, 200, 100)[0] == 0)
        #expect(try pixel(mask.region, 90, 300)[0] == 255)
        #expect(try pixel(mask.region, 70, 300)[0] == 0)
    }

    @Test func aRegionThatWasRubbedOutIsNone() {
        var region = MediaRegion()
        region.add(.stroke(.init(points: [.init(x: 0.5, y: 0.5)], width: 0.1, erases: false)))
        region.add(.stroke(.init(points: [.init(x: 0.5, y: 0.5)], width: 0.3, erases: true)))
        #expect(region.mask(width: 200, height: 200) == nil)
        #expect(MediaRegion().mask(width: 200, height: 200) == nil)
    }

    @Test func aStrokeSaysWhatOfThePaperItTouched() throws {
        let paper = try #require(MediaRegionPaper(width: 100, height: 100))
        let touched = paper.draw(.init(points: [.init(x: 0.5, y: 0.5)], width: 0.2, erases: false), from: 0)
        #expect(touched.contains(CGPoint(x: 0.41, y: 0.41)) && touched.width < 0.25)
    }
}
