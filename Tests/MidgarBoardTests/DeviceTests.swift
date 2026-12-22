#if canImport(ImageIO)
import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import MidgarBoard

@Suite("A picture on its way")
struct PictureTests {
    /// A picture of one colour with, on request, a camera's notes in it.
    private func picture(width: Int, height: Int, colour: [CGFloat], type: String = "public.jpeg", properties: [CFString: Any] = [:]) throws -> Data {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let canvas = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        canvas.setFillColor(CGColor(srgbRed: colour[0], green: colour[1], blue: colour[2], alpha: colour[3]))
        canvas.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, type as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(canvas.makeImage()), properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private func properties(of data: Data) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    /// The colour in the middle, as bytes.
    private func middle(of data: Data) throws -> [UInt8] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var pixel = [UInt8](repeating: 0, count: 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let canvas = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        canvas.draw(image, in: CGRect(x: -image.width / 2, y: -image.height / 2, width: image.width, height: image.height))
        return Array(pixel.prefix(3))
    }

    @Test("leaves where and when it was taken behind, and stands upright")
    func notes() throws {
        let notes: [CFString: Any] = [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 60.17, kCGImagePropertyGPSLatitudeRef: "N"],
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2026:12:22 10:00:00", kCGImagePropertyExifUserComment: "secret"],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: "iPhone"]
        ]
        let original = try picture(width: 400, height: 200, colour: [1, 0, 0, 1], properties: notes)
        let noted = try properties(of: original)
        #expect(noted[kCGImagePropertyGPSDictionary] != nil)
        let prepared = try #require(MidgarBoardPictures.fit(original))
        #expect(prepared.width == 200 && prepared.height == 400)
        let found = try properties(of: prepared.data)
        #expect(found[kCGImagePropertyGPSDictionary] == nil)
        #expect((found[kCGImagePropertyOrientation] as? Int ?? 1) == 1)
        #expect((found[kCGImagePropertyExifDictionary] as? [CFString: Any])?[kCGImagePropertyExifDateTimeOriginal] == nil)
        #expect((found[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFModel] == nil)
        #expect(!String(decoding: prepared.data, as: UTF8.self).contains("secret"))
    }

    @Test("gets smaller, never bigger")
    func size() throws {
        let screenshot = try #require(try MidgarBoardPictures.fit(picture(width: 1_320, height: 2_868, colour: [0, 0, 1, 1], type: "public.png")))
        #expect(screenshot.height == 2_400 && abs(screenshot.width - 1_105) <= 1)
        let small = try #require(try MidgarBoardPictures.fit(picture(width: 40, height: 30, colour: [0, 0, 1, 1])))
        #expect(small.width == 40 && small.height == 30)
    }

    @Test("lies on white where it was see-through")
    func transparency() throws {
        let clear = try #require(try MidgarBoardPictures.fit(picture(width: 50, height: 50, colour: [0, 0, 0, 0], type: "public.png")))
        let colour = try middle(of: clear.data)
        #expect(colour.allSatisfy { $0 > 250 })
    }

    @Test("fits what the service takes, however wild it is")
    func noise() throws {
        let side = 3_000
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<(side * side)).map { _ in UInt32.random(in: 0...UInt32.max, using: &generator) }
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let image = try #require(bytes.withUnsafeBytes { raw -> CGImage? in
            let provider = CGDataProvider(data: Data(raw) as CFData)
            return provider.flatMap { CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4, space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: $0, decode: nil, shouldInterpolate: false, intent: .defaultIntent) }
        })
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        let prepared = try #require(MidgarBoardPictures.fit(data as Data))
        #expect(prepared.data.count <= MidgarBoardPictures.mostBytes)
    }

    @Test("is not one when it is something else")
    func notAPicture() {
        #expect(MidgarBoardPictures.fit(Data("%PDF-1.7".utf8)) == nil)
        #expect(MidgarBoardPictures.fit(Data()) == nil)
    }
}

@MainActor
@Suite("What goes along")
struct DeviceTests {
    @Test("names the system and the kind of device")
    func facts() async throws {
        let facts = await MidgarBoardDevice.facts(connection: "wifi")
        let numbers = try #require(facts.system).filter(\.isNumber)
        #expect(!numbers.isEmpty)
        #expect(facts.device?.isEmpty == false)
        #expect(facts.channel == .debug)
        #expect(facts.connection == "wifi")
    }

    @Test("notices a new day and another time zone", arguments: [Notification.Name.NSCalendarDayChanged, .NSSystemTimeZoneDidChange])
    func days(_ name: Notification.Name) async {
        var days = MidgarBoardDevice.days().makeAsyncIterator()
        NotificationCenter.default.post(name: name, object: nil)
        #expect(await days.next() != nil)
    }

    @Test("knows the language of a sentence and does not guess that of a word")
    func language() {
        #expect(MidgarBoardReader.language(of: "Kello näyttää väärää aikaa, vaikka asetin sen eilen uudestaan.") == "fi")
        #expect(MidgarBoardReader.language(of: "") == nil)
    }
}
#endif
