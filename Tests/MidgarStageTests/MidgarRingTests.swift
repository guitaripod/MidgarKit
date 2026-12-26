import Foundation
import Testing
@testable import MidgarStage

private let own = MidgarHeroColor(hex: 0x4F7BFF)

private func ran(_ director: MidgarRingDirector, to end: Double, rate: Double = 120, _ each: (MidgarRingDirector) -> Void = { _ in }) -> MidgarRingDirector {
    var director = director
    for tick in 0...Int(end * rate) {
        director.move(to: Double(tick) / rate)
        each(director)
    }
    return director
}

@Suite("Ring")
struct MidgarRingTests {
    @Test("a lap ends where it began, whatever rate the display runs at", arguments: [30.0, 60, 120])
    func lapsClose(_ rate: Double) {
        let start = ran(MidgarRingDirector(MidgarRingLook(own: own)), to: 0, rate: rate).phase
        let end = ran(MidgarRingDirector(MidgarRingLook(own: own)), to: MidgarRingDirector.lap, rate: rate).phase
        #expect(abs(end - start) < 1e-6)
    }

    @Test("a friend's strand joins without a jump and ends whole")
    func strandsJoin() {
        var director = ran(MidgarRingDirector(MidgarRingLook(own: own)), to: 2)
        director.show(MidgarRingLook(own: own, friends: MidgarRingLook.friendColors.prefix(2).map { $0 }))
        var last = director.frame.strands
        var widest = 0.0
        for tick in 1...480 {
            director.move(to: 2 + Double(tick) / 120)
            widest = max(widest, abs(director.frame.strands - last))
            last = director.frame.strands
        }
        #expect(last == 3 && widest < 0.05)
    }

    @Test("two changes in a row carry on from where the first one was")
    func changesOverlap() {
        var director = ran(MidgarRingDirector(MidgarRingLook(own: own)), to: 2)
        director.show(MidgarRingLook(own: own, friends: [own, own]))
        for tick in 1...60 { director.move(to: 2 + Double(tick) / 120) }
        let before = director.frame.strands
        director.show(MidgarRingLook(own: own))
        #expect(abs(director.frame.strands - before) < 1e-9)
    }

    @Test("a finger holds the ring, throws it, and it comes back to its own pace")
    func turns() {
        var director = ran(MidgarRingDirector(MidgarRingLook(own: own)), to: 2)
        let held = director.phase
        director.turn(by: 0.25)
        for tick in 1...60 { director.move(to: 2 + Double(tick) / 120) }
        #expect(abs(director.phase - (held + 0.25)) < 1e-9)
        director.release(at: 40)
        #expect(director.spin <= 2.5)
        for tick in 1...1_200 { director.move(to: 2.5 + Double(tick) / 120) }
        #expect(director.spin == 0)
    }

    @Test("a still ring is one picture, and nothing makes it move")
    func still() {
        var director = MidgarRingDirector(MidgarRingLook(own: own, hasRoom: true), isStill: true)
        director.move(to: 0)
        let first = director.frame
        director.pulse()
        director.release(at: 2)
        director.move(to: 5)
        #expect(director.frame == first && first.fade == 1)
    }

    @Test("a page's ring runs at full rate while someone may look, then calms down; one behind a sidebar rests")
    func paces() {
        #expect(ran(MidgarRingDirector(MidgarRingLook(own: own)), to: 30, rate: 30).pace == .full)
        #expect(ran(MidgarRingDirector(MidgarRingLook(own: own)), to: 70, rate: 30).pace == .calm)
        #expect(ran(MidgarRingDirector(MidgarRingLook(own: own), role: .ambient), to: 5).pace == .rest)
    }

    @Test("more friends than the ring can tell apart are not drawn, and every strand has a colour")
    func crowds() {
        let look = MidgarRingLook(own: own, friends: Array(repeating: own, count: 12), hasRoom: true)
        #expect(look.strands == 8 && look.palette.count == 8)
        #expect(MidgarRingLook(own: own).palette.count == 8)
        #expect(ran(MidgarRingDirector(look), to: 1).frame.strands == 8)
    }
}

#if os(macOS)
import CoreGraphics
import ImageIO
import Metal
import UniformTypeIdentifiers

/// The ring as it is drawn. With `MIDGAR_SNAPSHOT_DIR` set the pictures are kept there for a person to look at.
@Suite("Ring pictures", .enabled(if: MTLCreateSystemDefaultDevice() != nil))
struct MidgarRingPictureTests {
    private func pixels(_ image: CGImage) -> [UInt8] {
        image.dataProvider?.data.map { [UInt8]($0 as Data) } ?? []
    }

    private func keep(_ image: CGImage, _ name: String) throws {
        guard let folder = ProcessInfo.processInfo.environment["MIDGAR_SNAPSHOT_DIR"] else { return }
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let page = try #require(CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        page.setFillColor(red: 0.016, green: 0.018, blue: 0.03, alpha: 1)
        page.fill(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        page.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let url = URL(fileURLWithPath: folder).appendingPathComponent("\(name).png")
        let file = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(file, try #require(page.makeImage()), nil)
        CGImageDestinationFinalize(file)
    }

    private func picture(_ frame: MidgarRingFrame, detail: MidgarRingRenderer.Detail = .page, width: Int = 1_179, height: Int = 960) throws -> CGImage {
        let device = try #require(MTLCreateSystemDefaultDevice())
        return try #require(try MidgarRingRenderer(device: device, pixelFormat: .bgra8Unorm, detail: detail).snapshot(frame, width: width, height: height))
    }

    @Test("the ring is there, lets the page through around it, and is clear at the view's edge", arguments: [0, 2, 5])
    func draws(_ friends: Int) throws {
        let look = MidgarRingLook(own: own, friends: Array(MidgarRingLook.friendColors.prefix(friends)), hasRoom: friends == 0)
        let image = try picture(ran(MidgarRingDirector(look), to: 3).frame)
        try keep(image, "ring-\(friends)")
        let bytes = pixels(image)
        let alphas = stride(from: 3, to: bytes.count, by: 4).map { bytes[$0] }
        #expect((alphas.max() ?? 0) > 200)
        #expect(alphas.prefix(image.width).allSatisfy { $0 < 6 } && alphas.suffix(image.width).allSatisfy { $0 < 6 })
    }

    @Test("the last picture of a lap and the first look alike")
    func closes() throws {
        var frame = ran(MidgarRingDirector(MidgarRingLook(own: own, friends: Array(MidgarRingLook.friendColors.prefix(3)))), to: 3).frame
        frame.phase = 0
        let first = pixels(try picture(frame, width: 600, height: 500))
        frame.phase = 1 - 1e-6
        let last = pixels(try picture(frame, width: 600, height: 500))
        let steps = zip(first, last).map { abs(Int($0) - Int($1)) }
        let apart = steps.filter { $0 > 4 }.count
        #expect((steps.max() ?? 0) <= 24 && apart < steps.count / 10_000, "\(apart) of \(steps.count), at most \(steps.max() ?? 0)")
    }

    @Test("the small ring of a sidebar draws too")
    func ambient() throws {
        let look = MidgarRingLook(own: own, friends: Array(MidgarRingLook.friendColors.prefix(2)))
        try keep(try picture(ran(MidgarRingDirector(look, role: .ambient), to: 3).frame, detail: .ambient, width: 900, height: 480), "ring-ambient")
    }
}
#endif
